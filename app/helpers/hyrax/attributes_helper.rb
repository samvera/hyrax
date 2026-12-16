# frozen_string_literal: true

module Hyrax
  module AttributesHelper
    def view_options_for(presenter)
      model_name = presenter.model.model_name.klass.to_s
      if presenter.respond_to?(:flexible?) && presenter.flexible?
        definitions = Hyrax::Schema.m3_schema_loader.view_definitions_for(schema: model_name, version: presenter.solr_document.schema_version,
                                                                          contexts: presenter.solr_document.contexts)
        definitions.reject { |_field, options| collection_page_only?(options) }
      else
        view_options_without_flexibility(presenter, model_name)
      end
    end

    def view_options_without_flexibility(presenter, model_name)
      model = presenter.model
      schema = schema(model)

      # no schema found for given model - try a few more fallbacks

      # if wings is enabled we may be able to use the model registry to find the new model
      if schema.nil? && !Hyrax.config.disable_wings
        new_model = Wings::ModelRegistry.reverse_lookup(model)
        schema = schema(new_model) if new_model
      end
      # Check if the model has a resource version
      if schema.nil?
        new_model = "#{model_name}Resource".safe_constantize
        schema = schema(new_model) if new_model
      end
      # If we still don't have a schema, assume we have a pre-valkyrie model
      if schema.nil?
        if model.respond_to?(:local_attributes)
          return model.local_attributes
        else
          return []
        end
      end

      Hyrax::Schema.simple_schema_loader.view_definitions_for(schema:)
    end

    # @param [String] model's class name
    # @return [Hash] the schema for the model or nil if not found
    def schema(model)
      return nil unless model.present?

      # If this is an ActiveFedoraDummyModel, get the schema from the actual model class
      if model.is_a?(Hyrax::ActiveFedoraDummyModel)
        actual_model = model.instance_variable_get(:@model)
        return schema(actual_model) if actual_model
      end

      # using respond_to? check because try? does not succeed with Dry::Types object that is returned by schema method
      return nil unless model.respond_to?(:schema)
      model.schema
    end

    # @param [String] field name
    # @param [Hash<Hash>] a nested hash of view options...
    #        {:render_term=>:based_near_label, :label=>{"en"=>"Title", "es"=>"Título"}, :html_dl=>true}
    # @return [String] the field name to be used for rendering
    def conform_field(field_name, options_hash)
      options_hash&.with_indifferent_access&.fetch('render_term', nil) || field_name
    end

    # @param [String] field name
    # @param [Hash<Hash>] a nested hash of view options...
    #        {:label=>{"en"=>"Title", "es"=>"Título"}, :html_dl=>true}
    # @return [Hash] the transformed options for the field
    def conform_options(field_name, view_options)
      hash_of_locales = view_options.delete(:display_label) || {}

      if hash_of_locales.present?
        view_options[:label] = hash_of_locales[locale] || hash_of_locales[:default]
      else
        view_options[:label] = (view_options[:render_term] || field_name).to_s
      end
      field = view_options[:label]
      translate = I18n.t(field, default: field) if field.match(/\./)
      if translate && translate != field
        view_options[:label] = translate
      else
        view_options[:label] = field_label(
          :"blacklight.search.fields.index.#{field}",
          :"blacklight.search.fields.show.#{field}",
          :"blacklight.search.fields.#{field}",
          field.to_s.humanize
        )
      end
      view_options[:base_url] = request.base_url if respond_to?(:request) && request.respond_to?(:base_url)
      # The renderer derives its facet from `search_field` or its own field, and
      # `conform_field` may hand it a `render_term` instead of this name.
      facet_base = view_options[:search_field] || view_options[:render_term] || field_name
      view_options[:label_facet_registered] = label_facet_registered?(facet_base)
      view_options
    end

    # Whether the catalog registered a label facet for this field. A renderer
    # cannot see blacklight_config, and a document can carry label fields that
    # the catalog has no facet for; Blacklight discards an `f[...]` naming an
    # unconfigured facet, which would turn a link into an unfiltered search.
    def label_facet_registered?(field_name)
      return false unless respond_to?(:blacklight_config) && blacklight_config.respond_to?(:facet_fields)

      prefix = Hyrax::ControlledVocabularyFieldValues.label_prefix(field_name)
      blacklight_config.facet_fields.key?("#{prefix}_sim")
    rescue StandardError
      false
    end

    # Returns true when the field should render in the work show page's
    # standard attribute list. Honors these view options:
    #   * `show_page: false` — suppresses the field on the show page for everyone.
    #   * `position: featured` — the field is rendered prominently near the top
    #     of the show page by the `featured_attributes` partial instead, so it is
    #     omitted from the attribute list to avoid duplicating it.
    #   * `admin_only: true` — only visible to users the ability reports as admins.
    #   * `editor_only: true` — only visible to users the presenter reports as editors.
    # Setting both `admin_only` and `editor_only` is effectively equivalent to
    # `admin_only` alone: admins are editors of every record, so they pass both
    # guards, but a plain editor of the record still fails the admin guard.
    def field_visible?(view_options, presenter)
      return false if view_options[:show_page] == false
      return false if view_options[:position].to_s == 'featured'
      !hidden_by_role_flags?(view_options) { presenter.try(:editor?) }
    end

    # The block says whether the user can edit the record; it runs only for an
    # `editor_only` field.
    def hidden_by_role_flags?(view_options)
      return true if view_options[:admin_only] && !current_ability.try(:admin?)
      return true if view_options[:editor_only] && !yield
      false
    end

    # The attributes of a resource that `admin_only` and `editor_only` hide from
    # the current user, by the rule {#field_visible?} applies on the show page.
    # A flexible resource keeps the attributes of the profile version it was
    # saved under, so the flags of that version and of the current one apply.
    #
    # @param [Hyrax::Resource] resource
    # @return [Array<Symbol>]
    def attributes_hidden_from_viewer(resource)
      schemas_with_role_flags(resource).flat_map do |schema|
        Hyrax::Schema.simple_schema_loader.view_definitions_for(schema:)
                     .select { |_name, options| hidden_by_role_flags?(options) { can?(:edit, resource) } }.keys
      end.map(&:to_sym).uniq
    end

    private

    def schemas_with_role_flags(resource)
      return [resource.class.schema] unless resource.flexible?

      own = resource.singleton_class.schema
      current_version = Hyrax::FlexibleSchema.current_schema_id.to_s
      return [own] if resource.schema_version.to_s == current_version

      current = resource.class.new(schema_version: current_version, contexts: resource.contexts)
      [own, current.singleton_class.schema]
    end

    private

    # `collection_page` is for collection pages, so on its own it does not put
    # a field on a work page.
    def collection_page_only?(view_options)
      view_options.without(*Hyrax::M3SchemaLoader.view_keys_ignored_for_show_page, :collection_page).empty?
    end
  end
end
