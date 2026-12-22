# frozen_string_literal: true

module Hyrax
  ##
  # @api private
  #
  # Read m3 profiles from the database
  #
  # @see config/metadata_profiles/m3_profile.yaml for an example configuration
  class M3SchemaLoader < Hyrax::SchemaLoader
    # View option keys that on their own do not put a property on a work page,
    # or in a collection page list that reads view options.
    def self.view_keys_ignored_for_show_page
      keys = %i[display_label admin_only editor_only]
      keys += %i[search_results search_results_truncate] if Flipflop.separate_profile_views?
      keys
    end

    def view_definitions_for(schema:, version: 1, contexts: nil)
      definitions(schema, version, contexts).each_with_object({}) do |definition, hash|
        view_options = definition.view_options
        # display_label, admin_only, and editor_only keys are always added to
        # the view_options hash, and with separate profile views the
        # search_results options only decide the catalog's columns. If there
        # are no other view options, skip this field.
        next if view_options.without(*self.class.view_keys_ignored_for_show_page).empty?

        hash[definition.name] = definition.view_options
      end
    end

    def config_paths(schema_name = 'm3_profile')
      config_search_paths.collect do |root_path|
        path = root_path.to_s + "/config/metadata_profiles/#{schema_name}.yaml"
        path if File.exist?(path)
      end.compact
    end

    def current_version
      Hyrax::FlexibleSchema.current_schema_id
    rescue ActiveRecord::StatementInvalid # allow for moments when the database is not yet initialized
      0
    end

    private

    ##
    # @param [#to_s] schema_name
    # @return [Enumerable<AttributeDefinition]
    def definitions(schema_name, version, contexts = nil)
      contextual_attributes(schema_name, version, contexts).map do |name, config|
        # Compound subproperties (entries declaring `available_on: { properties:
        # [...] }`) are not standalone resource attributes — they are gathered
        # into their parent compound by Hyrax::CompoundSchema. Exclude them here
        # so they get no accessor, form input, or index rule of their own.
        next if subproperty_config?(config)

        M3AttributeDefinition.new(name, config)
      end.compact
    rescue ActiveRecord::StatementInvalid
      Rails.logger.error "Skipping definition load for migrations to run"
      []
    end

    ##
    # @return [Hash{String => Hash}] all attribute configs for the schema,
    #   INCLUDING subproperties (see {SchemaLoader#raw_attribute_configs}), with
    #   the same context filtering {#definitions} applies.
    def raw_definitions(schema_name, version, contexts = nil)
      contextual_attributes(schema_name, version, contexts).to_h
    rescue ActiveRecord::StatementInvalid
      Rails.logger.error "Skipping definition load for migrations to run"
      {}
    end

    # The schema's attributes after context filtering (but before the
    # subproperty exclusion {#definitions} applies). Yields `[name, config]`.
    def contextual_attributes(schema_name, version, contexts = nil)
      attributes = resolve_schema(version)&.attributes_for(schema_name)
      attributes ||= fallback_schema_for(schema_name)
      attributes.filter_map do |name, config|
        # We might be able to consolidate these conditions, but they have been kept separate to make it easier to reason about
        # If there is a context filter on the metadata field and no context is set, skip it
        next if contexts.blank? && config['context'].present?

        # If there is a context filter on the metadata field and we have set a context, but the context does not match, skip it
        next if contexts.present? && config['context'].present? && !(Array(contexts) & Array(config['context'])).any?

        # Wew, we are in the clear to use this field
        [name, config]
      end
    end

    # The flexible schema to read attributes from: the requested version, else a
    # freshly-created default, else the latest existing row. Any of these may be
    # nil during early boot or on a fresh DB, so callers must guard with `&.`.
    # (`create_default_schema` returns nil when a row already exists; `find_by`
    # misses when `version` is unknown.)
    def resolve_schema(version)
      Hyrax::FlexibleSchema.find_by(id: version) ||
        Hyrax::FlexibleSchema.create_default_schema ||
        Hyrax::FlexibleSchema.order(:created_at).last
    end

    # rubocop:disable Metrics/MethodLength
    def fallback_schema_for(_schema_name)
      { "title" =>
        { "cardinality" => { "minimum" => 1 },
          "data_type" => "array",
          "controlled_values" => { "format" => "http://www.w3.org/2001/XMLSchema#string", "sources" => ["null"] },
          "definition" =>
          { "default" =>
            "Enter a standardized title for display. If only one title is needed, transcribe the title from the source itself." },
          "display_label" => { "default" => "Title" },
          "index_documentation" => "displayable, searchable",
          "indexing" => ["title_sim", "title_tesim"],
          "form" => { "primary" => true, "multiple" => true },
          "mappings" =>
          { "metatags" => "twitter:title, og:title",
            "mods_oai_pmh" => "mods:titleInfo/mods:title",
            "qualified_dc_pmh" => "dcterms:title",
            "simple_dc_pmh" => "dc:title" },
          "property_uri" => "http://purl.org/dc/terms/title",
          "range" => "http://www.w3.org/2001/XMLSchema#string",
          "requirement" => "required",
          "sample_values" => ["Pencil drawn portrait study of woman"],
          "view" => { "label" => { "en" => "Title", "es" => "Título" }, "html_dl" => true },
          "type" => "string",
          "predicate" => "http://purl.org/dc/terms/title",
          "index_keys" => ["title_sim", "title_tesim"],
          "multiple" => true,
          "context" => nil } }
    end
    # rubocop:enable Metrics/MethodLength

    ##
    # @api private
    #
    # M3-specific AttributeDefinition that properly handles cardinality-based requirements
    class M3AttributeDefinition < Hyrax::SchemaLoader::AttributeDefinition
      ##
      # @return [Hash{Symbol => Object}]
      def form_options
        options = super

        # Check if minimum cardinality makes this field required
        options = options.merge(required: true) if cardinality_required?

        options
      end

      private

      def cardinality_required?
        cardinality = config['cardinality']
        return false unless cardinality.is_a?(Hash)

        minimum = cardinality['minimum']
        minimum.present? && minimum.to_i >= 1
      end
    end
  end
end
