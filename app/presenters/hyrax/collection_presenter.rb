# frozen_string_literal: true
module Hyrax
  class CollectionPresenter
    include ModelProxy
    include PresentsAttributes
    include MissingMethodBehavior
    include ActionView::Helpers::NumberHelper
    include ActionView::Helpers::TagHelper
    attr_accessor :solr_document, :current_ability, :request
    attr_reader :subcollection_count
    attr_accessor :parent_collections # This is expected to be a Blacklight::Solr::Response with all of the parent collections
    attr_writer :collection_type

    class_attribute :create_work_presenter_class
    self.create_work_presenter_class = Hyrax::SelectTypeListPresenter

    # @param [SolrDocument] solr_document
    # @param [Ability] current_ability
    # @param [ActionDispatch::Request] request the http request context
    def initialize(solr_document, current_ability, request = nil)
      @solr_document = solr_document
      @current_ability = current_ability
      @request = request
      @subcollection_count = 0
      define_dynamic_methods if solr_document.try(:flexible?)
    end

    def self.profile_readers
      @profile_readers ||= Set.new
    end

    # CurationConcern methods
    delegate :stringify_keys, :human_readable_type, :collection?, :representative_id,
             :to_s, :schema_version, to: :solr_document

    delegate(*Hyrax::CollectionType.settings_attributes, to: :collection_type, prefix: :collection_type_is)
    alias nestable? collection_type_is_nestable?

    def collection_type
      @collection_type ||= Hyrax::CollectionType.find_by_gid!(collection_type_gid)
    end

    # Metadata Methods
    delegate :title, :description, :creator, :contributor, :subject, :publisher, :keyword, :language, :embargo_release_date,
             :lease_expiration_date, :license, :date_created, :resource_type, :based_near, :related_url, :identifier, :thumbnail_path,
             :title_or_label, :collection_type_gid, :create_date, :modified_date, :visibility, :edit_groups, :edit_people,
             to: :solr_document

    # The standard metadata terms displayed by
    # app/views/collections/_show_descriptions.html.erb. Compound terms are
    # appended per instance (see {#terms}); they can't be resolved at the class
    # level because a flexible schema is per-resource (keyed by the indexed
    # schema_version) and mutable at runtime.
    DEFAULT_TERMS = [:total_items, :alternative_title, :size, :resource_type, :creator, :contributor,
                     :keyword, :license, :publisher, :date_created, :subject, :language, :identifier,
                     :based_near, :related_url].freeze

    # The standard (non-compound) terms. Class-level so downstream apps can
    # override the list (e.g. to remove a term); the instance {#terms} builds on
    # this and appends the per-resource compound terms.
    def self.terms
      DEFAULT_TERMS.dup
    end

    # This collection's displayed terms: the app's Hyrax.config.collection_terms
    # when set (not for admin sets), otherwise the class-level standard terms (honoring any downstream
    # override) plus its inline compound terms, which are resolved from the
    # backing document so they are correct in flexible mode.
    def terms
      listed_terms&.dup || self.class.terms + compound_terms
    end

    def listed_terms
      Hyrax.config.collection_terms unless is_a?(Hyrax::AdminSetPresenter)
    end

    def profile_property(name)
      profile_properties[name.to_s]
    end

    # @return [Hash{String => Hash}] the profile entries for this collection's
    #   class under the profile it was saved with, by property name, leaving out
    #   entries limited to a context, which an admin set sets for its works, and
    #   compound subproperties, whose `name:` is only an alias within the compound
    def profile_properties
      @profile_properties ||= Hyrax::FlexibleSchema.profile_for(solr_document.schema_version).to_h.fetch('properties', {}).each_with_object({}) do |(key, details), by_name|
        next unless available_on_this_class?(details) && Array(details.dig('available_on', 'context')).empty?
        next if details.dig('available_on', 'properties').present?

        by_name[details['name'] || key] = details
      end
    end

    def profile_reader?(name)
      Hyrax::CollectionPresenter.profile_readers.include?(name.to_s) && respond_to?(name) && solr_document.try(:flexible?) == true
    end

    def terms_with_values
      terms.select { |t| (listed_terms.nil? || readable_term?(t)) && self[t].present? }
    end

    def readable_term?(term)
      return false unless respond_to?(term)
      return true if profile_reader?(term)

      %i[size total_items].include?(term.to_sym) || solr_document.respond_to?(term) || compound_term?(term)
    end

    # Inline compound terms for this collection (card compounds render
    # separately via `render_compound_cards`). Resolved from the backing
    # document. See documentation/compound_fields.md.
    def compound_terms
      compound_schema.inline_compound_names
    rescue StandardError
      []
    end

    def compound_term?(term)
      compound_terms.include?(term.to_sym)
    end

    # All compound names (inline + card) declared for this collection, used to
    # delegate the readers to the solr document below.
    def all_compound_names
      compound_schema.compound_names
    rescue StandardError
      []
    end

    # Delegate compound readers to the solr document so the card display
    # resolves on a collection as on a work. Via method_missing because the
    # compound set is schema-driven, not known at class-definition time.
    def respond_to_missing?(name, include_private = false)
      all_compound_names.include?(name.to_sym) || super
    end

    def method_missing(name, *args, &block)
      return solr_document.send(name, *args, &block) if all_compound_names.include?(name.to_sym)
      super
    end

    # The compound schema for this collection, resolved from the backing Solr
    # document (so it reflects the resource's own schema_version in flexible
    # mode, rather than an empty or stale class-level schema). Memoized.
    def compound_schema
      @compound_schema ||= Hyrax::CompoundSchema.for_solr_document(solr_document)
    end

    ##
    # @param [Symbol] key
    # @return [Object]
    def [](key)
      case key
      when :size
        size
      when :total_items
        total_items
      else
        return public_send(key) if profile_reader?(key)
        # A declared compound with no indexed `<name>_json_ss` blob has no reader
        # defined on the document; treat it as empty rather than raising.
        return compound_value(key) if compound_term?(key) && !solr_document.respond_to?(key)
        solr_document.send key
      end
    end

    # The rows for a declared-but-empty compound term, coerced from the absent
    # blob exactly as the SolrDocument reader would (nil => []).
    def compound_value(key)
      Hyrax::SolrDocument::Metadata::Solr::CompoundEntries.coerce(solr_document["#{key}_json_ss"])
    end

    # @deprecated to be removed in 4.0.0; this feature was replaced with a
    #   hard-coded null implementation
    # @return [String] 'unknown'
    def size
      Hyrax.deprecator(4).warn('#size has been deprecated for removal in Hyrax 4.0.0; ' \
                       'The implementation of the indexed Collection size ' \
                       'feature is extremely inefficient, so it has been removed. ' \
                       'This method now returns a hard-coded `"unknown"` for ' \
                       'compatibility.')
      'unknown'
    end

    def total_items
      field_pairs = { "member_of_collection_ids_ssim" => id.to_s }
      SolrQueryService.new
                      .with_field_pairs(field_pairs: field_pairs)
                      .count
    end

    def total_viewable_items
      field_pairs = { "member_of_collection_ids_ssim" => id.to_s }
      SolrQueryService.new
                      .with_field_pairs(field_pairs: field_pairs)
                      .accessible_by(ability: current_ability)
                      .count
    end

    def total_viewable_works
      field_pairs = { "member_of_collection_ids_ssim" => id.to_s }
      SolrQueryService.new
                      .with_field_pairs(field_pairs: field_pairs)
                      .with_generic_type(generic_type: "Work")
                      .accessible_by(ability: current_ability)
                      .count
    end

    def total_viewable_collections
      field_pairs = { "member_of_collection_ids_ssim" => id.to_s }
      SolrQueryService.new
                      .with_field_pairs(field_pairs: field_pairs)
                      .with_generic_type(generic_type: "Collection")
                      .accessible_by(ability: current_ability)
                      .count
    end

    def collection_type_badge
      tag.span(collection_type.title, class: "badge", style: "background-color: " + collection_type.badge_color + ";")
    end

    # The total number of parents that this collection belongs to, visible or not.
    def total_parent_collections
      parent_collections.blank? ? 0 : parent_collections.response['numFound']
    end

    # The number of parent collections shown on the current page. This will differ from total_parent_collections
    # due to pagination.
    def parent_collection_count
      parent_collections.blank? ? 0 : parent_collections.documents.size
    end

    def user_can_nest_collection?
      current_ability.can?(:deposit, solr_document)
    end

    def editor?
      current_ability.can?(:edit, self)
    end

    def user_can_create_new_nest_collection?
      current_ability.can?(:create_collection_of_type, collection_type)
    end

    def show_path
      Hyrax::Engine.routes.url_helpers.dashboard_collection_path(id, locale: (I18n.locale unless I18n.locale == I18n.default_locale))
    end

    ##
    # @return [#to_s, nil] a download path for the banner file
    def banner_file
      banner = CollectionBrandingInfo.find_by(collection_id: id, role: "banner")
      "/" + banner.local_path.split("/")[-4..-1].join("/") if banner
    end

    # @return [Boolean] true unless the collection has a thumbnail of its own
    #   rather than the image Hyrax shows for every collection without one
    def default_thumbnail?
      thumbnail_path.blank? || undigested_asset_path(thumbnail_path) == undigested_asset_path(Hyrax::CollectionThumbnailPathService.default_image)
    end

    def logo_record
      CollectionBrandingInfo.where(collection_id: id, role: "logo")
                            .select(:local_path, :alt_text, :target_url).map do |logo|
        { alttext: logo.alt_text,
          file: File.split(logo.local_path).last,
          file_location: "/#{logo.local_path.split('/')[-4..-1].join('/')}",
          linkurl: logo.target_url }
      end
    end

    # A presenter for selecting a work type to create
    # this is needed here because the selector is in the header on every page
    def create_work_presenter
      @create_work_presenter ||= create_work_presenter_class.new(current_ability.current_user)
    end

    def create_many_work_types?
      create_work_presenter.many?
    end

    def draw_select_work_modal?
      create_many_work_types?
    end

    def first_work_type
      create_work_presenter.first_model
    end

    def subcollection_count=(total)
      @subcollection_count = total unless total.nil?
    end

    # For the Managed Collections tab, determine the label to use for the level of access the user has for this admin set.
    # Checks from most permissive to most restrictive.
    # @return String the access label (e.g. Manage, Deposit, View)
    def managed_access
      return I18n.t('hyrax.dashboard.my.collection_list.managed_access.manage') if current_ability.can?(:edit, solr_document)
      return I18n.t('hyrax.dashboard.my.collection_list.managed_access.deposit') if current_ability.can?(:deposit, solr_document)
      return I18n.t('hyrax.dashboard.my.collection_list.managed_access.view') if current_ability.can?(:read, solr_document)
      ''
    end

    # Determine if the user can perform batch operations on this collection.  Currently, the only
    # batch operation allowed is deleting, so this is equivalent to checking if the user can delete
    # the collection determined by criteria...
    # * user must be able to edit the collection to be able to delete it
    # * the collection does not have to be empty
    # @return Boolean true if the user can perform batch actions; otherwise, false
    def allow_batch?
      return true if current_ability.can?(:edit, solr_document)
      false
    end

    private

    # The path indexed with a collection keeps the asset host and digest of
    # the deploy that indexed it, which a later deploy's path no longer shares.
    def undigested_asset_path(path)
      path.to_s.sub(%r{\A(?:[a-z][a-z0-9+.-]*:)?//[^/]+}i, '').sub(/-\h{8,}(?=\.\w+\z)/, '')
    end

    def define_dynamic_methods
      profile_properties.each do |name, details|
        next if self.class.method_defined?(name) || Object.private_method_defined?(name) || nested_or_compound?(details)

        Hyrax::CollectionPresenter.profile_readers << name
        self.class.send(:define_method, name) do |*|
          document_value = solr_document.public_send(name) if solr_document.respond_to?(name)
          document_value.presence || profile_value(name)
        end
      end
    end

    def nested_or_compound?(details)
      details['type'] == 'hash' || details.dig('available_on', 'properties').present?
    end

    def available_on_this_class?(details)
      Array(details.dig('available_on', 'class')).map { |name| name.to_s.delete_prefix('::') }.include?(solr_document.hydra_model.to_s)
    end

    def profile_value(name)
      details = profile_property(name).to_h
      value = Array(details['indexing']).lazy.map { |index_key| solr_document[index_key] }.find(&:present?)
      return Array.wrap(value) if Hyrax::FlexibleSchema.multiple_values?(details)

      value || ''
    end
  end
end
