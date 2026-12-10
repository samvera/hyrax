# frozen_string_literal: true

module Hyrax
  module Forms
    ##
    # @api public
    #
    # This form wraps +Hyrax::ChangeSet+ in the +HydraEditor::Form+ interface.
    class ResourceForm < Hyrax::ChangeSet # rubocop:disable Metrics/ClassLength
      ##
      # @api private
      #
      # @note includes special handling for Wings, to support compatibility
      #   with `etag`-driven, application-side lock checks. for non-wings adapters
      #   we want to move away from application side lock validation and rely
      #   on the adapter/database features instead.
      LockKeyPrepopulator = proc do |_options|
        if Hyrax.config.disable_wings || !Hyrax.metadata_adapter.is_a?(Wings::Valkyrie::MetadataAdapter)
          Hyrax.logger.info "trying to prepopulate a lock token for " \
                            "#{self.class.inspect}, but optimistic locking isn't " \
                            "supported for the configured adapter: #{Hyrax.metadata_adapter.class}"
          self.version = ''
        else
          self.version =
            model.persisted? ? Wings::ActiveFedoraConverter.convert(resource: model).etag : ''
        end
      end

      include BasedNearFieldBehavior
      include CompoundFieldBehavior
      class_attribute :model_class

      property :human_readable_type, writable: false
      property :date_modified, readable: false
      property :date_uploaded, readable: false

      # provide a lock token for optimistic locking; we name this `version` for
      # backwards compatibility
      #
      # Hyrax handles lock token validation on the application side for legacy
      # models and Wings so we provide a token even if optimistic locking on
      # the model is disabled
      #
      # @see https://github.com/samvera/valkyrie/wiki/Optimistic-Locking
      property :version, virtual: true, prepopulator: LockKeyPrepopulator

      # Wire validators with `attributes:` through `validation { ... }` rather
      # than the bare `validates_with`. Reform's `validates_with` shim closes
      # over the args array, so the options hash (`{attributes: [:foo]}`) is
      # shared across heritage replays. ActiveModel mutates that hash on each
      # call (`options[:class] = self`, then `options.delete(:attributes)`
      # inside `EachValidator#initialize`). The first replay leaves the hash
      # without `:attributes`; the second replay raises
      # `:attributes cannot be blank` and the subclass crashes at load time.
      # Wrapping in `validation(name: :default, inherit: true) { ... }` rebuilds
      # the literal options hash on every replay so each subclass gets its own
      # clean copy. This pattern applies to *any* `validates_with` that takes
      # an `attributes:` keyword.

      # Required-compound / required-sub-property validation. Wired through a
      # `validation { ... }` block (not a bare `validates_with`) because these
      # are Reform/Disposable forms — a bare `validates_with` does not hook into
      # Reform's `validate`, so it would never run. Record-level (no
      # `attributes:`), so it is replay-safe.
      validation(name: :default, inherit: true) do
        validates_with Hyrax::CompoundEntryValidator
      end

      ##
      # @api public
      #
      # Forms should be initialized with an explicit +resource:+ parameter to
      # match indexers.
      # rubocop:disable Metrics/MethodLength, Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
      def initialize(deprecated_resource = nil, resource: nil)
        r = resource || deprecated_resource
        if r.flexible?
          self.class.deserializer_class = nil # need to reload this on first use after schema is loaded
          reset_flexible_definitions!
          singleton_class.schema_definitions = self.class.definitions
          contexts = r.respond_to?(:contexts) ? r.contexts : nil
          current_schema_fields = Hyrax::Schema.m3_schema_loader.form_definitions_for(schema: r.class.name, version: Hyrax::FlexibleSchema.current_schema_id, contexts: contexts)
          current_schema_fields.each do |field_name, options|
            singleton_class.property field_name.to_sym, options.merge(display: options.fetch(:display, true), default: [])
          end
          # Register the virtual `<compound>_attributes` populators on the
          # singleton before `super`, so they are part of Reform's schema for
          # this instance (non-flexible mode wires them at class load).
          # Resolve against the current schema version, not `r` — whose stored
          # version may predate a compound the readers above already added.
          register_compound_fields!(resource_at_current_schema(r)) if respond_to?(:register_compound_fields!)
        end

        if resource.nil?
          if !deprecated_resource.nil?
            Hyrax.deprecator.warn "Initializing Valkyrie forms without an explicit resource parameter is deprecated. Pass the resource with `resource:` instead."
            # Remove form definitions for attributes the model doesn't support,
            # mirroring the cleanup in the resource: keyword path below.
            if deprecated_resource.respond_to?(:flexible?) && deprecated_resource.flexible?
              to_remove = singleton_class.definitions.select { |k, v| !deprecated_resource.respond_to?(k) && v.instance_variable_get("@options")[:display] }
              to_remove.keys.each { |removed_field| singleton_class.definitions.delete(removed_field) }
            end
            super(deprecated_resource)
          else
            super()
          end
        else
          # make a new resource with all of the existing attributes
          if resource.flexible?
            hash = resource.attributes.dup
            hash[:schema_version] = Hyrax::FlexibleSchema.current_schema_id
            resource = resource.class.new(hash)
            # find any fields removed by the current schema
            current_field_keys = current_schema_fields.keys.map(&:to_s)
            to_remove = singleton_class.definitions.select { |k, v| !current_field_keys.include?(k.to_s) && v.instance_variable_get("@options")[:display] }
            to_remove.keys.each do |removed_field|
              singleton_class.definitions.delete(removed_field)
            end
          end

          super(resource)
        end
      end
      # rubocop:enable Metrics/MethodLength, Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity

      class << self
        def inherited(subclass)
          # Field Behaviors must be prepended onto every subclass so their
          # `deserialize!` overrides land above Reform's base method on the
          # ancestor chain. Each behavior gates itself internally and is a
          # no-op when its feature is off or its property isn't on the
          # subclass's model.
          subclass.prepend(BasedNearFieldBehavior)
          subclass.prepend(RedirectsFieldBehavior)
          subclass.prepend(CompoundFieldBehavior)
          super
        end

        ##
        # A flexible form declares its profile's fields at build time (see
        # {#initialize}) into definitions its class shares with every other
        # instance, so two forms built at once (concurrent jobs, Puma threads)
        # can strip each other's fields mid-validation. Each flexible form is
        # therefore built from a throwaway subclass that owns its definitions.
        def new(*args, **kwargs, &block)
          resource = kwargs.fetch(:resource) { args.first }
          return super if per_build_class? || !resource.try(:flexible?)

          base = self
          Class.new(self) do
            # Start from the form class's current definitions rather than
            # Declarative's replay of its `property` calls, which would drop
            # anything set on them since, such as `required_fields=`.
            @definitions = base.definitions.dup
            define_singleton_method(:name) { base.name }
            define_singleton_method(:to_s) { base.to_s }
            define_singleton_method(:inspect) { base.inspect }
            define_singleton_method(:per_build_class?) { true }
          end.new(*args, **kwargs, &block)
        end

        ##
        # @return [Boolean] whether this class is the throwaway subclass {.new}
        #   builds a single flexible form from
        def per_build_class?
          false
        end

        def check_if_flexible(model)
          return unless model.respond_to?(:flexible?) && model.flexible?
          include FlexibleFormBehavior
          include Hyrax::FormFields(model.to_s, definition_loader: Hyrax::Schema.m3_schema_loader)
        end

        ##
        # @api public
        #
        # Factory for generic, per-work froms
        #
        # @example
        #   monograph  = Monograph.new
        #   change_set = Hyrax::Forms::ResourceForm.for(resource: monograph)
        def for(deprecated_resource = nil, resource: nil, admin_set_id: nil)
          if resource.nil? && !deprecated_resource.nil?
            Hyrax.deprecator.warn "Initializing Valkyrie forms without an explicit resource parameter is deprecated. Pass the resource with `resource:` instead."
            return self.for(resource: deprecated_resource, admin_set_id: admin_set_id)
          end
          apply_admin_set_contexts(resource: resource, admin_set_id: admin_set_id)
          klass = "#{resource.class.name}Form".safe_constantize
          klass ||= Hyrax::Forms::ResourceForm(resource.class)
          begin
            klass.new(resource: resource)
          rescue ArgumentError
            Hyrax.deprecator.warn "Initializing Valkyrie forms without an explicit resource parameter is deprecated. #{klass} should be updated accordingly."
            klass.new(resource)
          end
        end

        private

        def apply_admin_set_contexts(resource:, admin_set_id:)
          return if admin_set_id.blank?
          return unless resource.respond_to?(:flexible?) && resource.flexible?
          admin_set = Hyrax.query_service.find_by(id: admin_set_id)
          return unless admin_set&.respond_to?(:contexts)
          contexts = Array(admin_set.contexts)
          resource.contexts = contexts if contexts.present?
        rescue Valkyrie::Persistence::ObjectNotFoundError
          nil
        end

        ##
        # @return [Array<Symbol>] list of required field names as symbols
        def required_fields
          schema_definitions
            .select { |_, definition| definition[:required] }
            .keys.map(&:to_sym)
        end

        ##
        # @param [Enumerable<#to_s>] fields
        #
        # @return [Array<Symbol>] list of required field names as symbols
        def required_fields=(fields)
          fields = fields.map(&:to_s)
          raise(KeyError) unless fields.all? { |f| schema_definitions.key?(f) }

          fields.each { |field| schema_definitions[field].merge!(required: true) }

          required_fields
        end

        ##
        # The form's own properties. Memoized on the first call, which
        # {ResourceForm#reset_flexible_definitions!} makes before any profile
        # field has been added, so the snapshot excludes them.
        def static_schema_definitions
          @static_schema_definitions ||= definitions.dup
        end

        def schema_definitions
          @definitions
        end

        def schema_definitions=(values)
          @definitions = values
        end

        def expose_class
          @expose_class = Class.new(Disposable::Expose).from(schema_definitions.values)
        end

        public :expose_class, :required_fields, :required_fields=, :schema_definitions, :schema_definitions=, :static_schema_definitions
      end
      ##
      # @param [#to_s] attr
      # @param [Object] value
      #
      # @return [Object] the set value
      def []=(attr, value)
        public_send("#{attr}=".to_sym, value)
      end

      ##
      # @deprecated use model.class instead
      #
      # @return [Class]
      def model_class # rubocop:disable Rails/Delegate
        model.class
      end

      ##
      # @return [Array<Symbol>] terms for display 'above-the-fold', or in the most
      #   prominent form real estate
      def primary_terms
        terms = _form_field_definitions
                .select { |_, definition| definition[:primary] }
                .keys.map(&:to_sym) - compound_terms

        terms = [:schema_version, :contexts] + terms if model.flexible?
        terms
      end

      ##
      # @return [Array<Symbol>] terms for display 'below-the-fold'
      def secondary_terms
        _form_field_definitions
          .select { |_, definition| definition[:display] && !definition[:primary] }
          .keys.map(&:to_sym) - compound_terms
      end

      ##
      # @return [Array<Symbol>] compound attribute terms, rendered by the
      #   compound form partials rather than as scalar fields (and so excluded
      #   from {#primary_terms} / {#secondary_terms}).
      def compound_terms
        return [] unless respond_to?(:model) && model
        Hyrax::CompoundSchema.for(model).compound_names
      rescue StandardError
        []
      end

      ##
      # @return [Array<Symbol>] compounds whose `form: { primary: true }`, shown
      #   in the primary form section alongside the primary scalar terms.
      def primary_compound_terms
        compound_terms.select { |term| compound_primary?(term) }
      end

      ##
      # @return [Array<Symbol>] compounds that are not primary (the default),
      #   shown in the "Additional fields" section.
      def secondary_compound_terms
        compound_terms.reject { |term| compound_primary?(term) }
      end

      ##
      # @return [Boolean] whether there are terms to display 'below-the-fold'
      #   (secondary scalar terms or non-primary compounds)
      def display_additional_fields?
        secondary_terms.any? || secondary_compound_terms.any?
      end

      ##
      # The form input widget requested for a term via the schema's
      # `form: { input_type: ... }` option (e.g. `:rich_text`). Used by the
      # edit-field partial lookup to render a richer editor than the default
      # text input. Returns +nil+ when no input type is declared.
      #
      # @param [#to_sym] term
      # @return [Symbol, nil]
      def input_type(term)
        definition = _form_field_definitions[term.to_sym] || _form_field_definitions[term.to_s]
        return if definition.nil?

        value = definition[:input_type]
        value&.to_sym
      end

      delegate :flexible?, to: :model

      private

      # The flexible schema is declared on the singleton, but +Declarative+
      # resolves +definitions+ as <tt>@definitions ||= ...</tt> on whichever
      # object receives it, so the singleton and the class share one container
      # and each build writes its profile's fields onto the class. Without this
      # reset, a form built for one profile inherits the fields of whichever
      # profile was built before it.
      def reset_flexible_definitions!
        baseline = self.class.static_schema_definitions
        definitions = self.class.definitions
        (definitions.keys - baseline.keys).each { |name| definitions.delete(name) }
      end

      # A copy of the resource loaded at the current schema version, so its
      # singleton schema reflects the live profile (including compounds added
      # after the resource's stored version). Falls back to the original
      # resource if the rebuild fails.
      def resource_at_current_schema(resource)
        return resource unless resource.respond_to?(:attributes) && resource.class.respond_to?(:new)
        hash = resource.attributes.dup
        hash[:schema_version] = Hyrax::FlexibleSchema.current_schema_id
        resource.class.new(hash)
      rescue StandardError => e
        Hyrax.logger.debug("ResourceForm: could not rebuild resource at current schema: #{e.message}")
        resource
      end

      # Whether a compound declares `form: { primary: true }`. Defaults to false
      # (compounds render in "Additional fields" unless explicitly primary),
      # mirroring how secondary scalar terms are derived. Read from the compound
      # definition, which carries the flag in both flex modes.
      def compound_primary?(term)
        Hyrax::CompoundSchema.for(model).primary?(term)
      rescue StandardError
        false
      end

      def _form_field_definitions
        if model.flexible?
          singleton_class.schema_definitions
        else
          self.class.definitions
        end
      end
    end
  end
end
