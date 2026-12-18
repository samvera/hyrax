# frozen_string_literal: true
module Sipity
  ##
  # A proxy for the entity (e.g. a repository Object) that is being processed
  # via workflows.
  #
  # Objects of this class (and their underlying database records) represent
  # another object in the context of the workflow process. By using a proxy,
  # we can avoid polluting the repository object's data and behavior with
  # things related to workflow processing. This means we can move an object into
  # and through a workflow without making changes independently from curatorial
  # considerations (e.g. metadata changes).
  #
  # Keeping this object and interface separate also presents a clear seam for
  # alternative solutions.
  #
  # The {Sipity::Entity} relates to repository objects via a +GlobalID+ URI via
  # {#proxy_for_global_id}. Since the repository objects aren't assumed to be
  # +ActiveRecord+ or +ActiveModel+ compatible, we use the URI-based system
  # provided by +GlobalID+ to ensure that this relationship functions independent
  # of the modelling system used for the respository objects. {#proxy_for} is
  # provided as a convenience method for retrieving the underlying repository
  # object.
  #
  # Each {Sipity::Entity} holds a relationship to a {Sipity::Workflow}, which is
  # the active workflow on the object represented by the {Entity}. It also holds
  # a reference to a {Sipity::WorkflowState}, which is the current state of the
  # object within the workflow.
  #
  # @example To get the Sipity::Entity for a work
  #   work = GenericWork.first
  #   Sipity::Entity(work)
  #   => #<Sipity::Entity id: 1, proxy_for_global_id: "gid://whatever/GenericWork/3x816m604",
  # workflow_id: 8, workflow_state_id: 20, created_at: "2017-07-07 13:39:42", updated_at: "2017-07-07 13:39:42">
  #
  # @see https://github.com/rails/globalid Rails' GlobalID library
  class Entity < ActiveRecord::Base
    self.table_name = 'sipity_entities'

    belongs_to :workflow, class_name: 'Sipity::Workflow'
    belongs_to :workflow_state,
               optional: true,
               class_name: 'Sipity::WorkflowState'

    has_many :entity_specific_responsibilities, dependent: :destroy, class_name: 'Sipity::EntitySpecificResponsibility'

    has_many :comments,
             dependent: :destroy,
             class_name: 'Sipity::Comment'

    ##
    # An entity created while its resource was in Fedora is stored under the
    # ActiveFedora model name (e.g. gid://app/GenericWork/123) instead of the
    # Valkyrie proxy GlobalID. Finding one by the proxy GlobalID rewrites it to
    # the proxy GlobalID, so the resource is loaded to work out its legacy
    # model names only once per entity; {.rewrite_legacy_global_ids} rewrites
    # them all up front. An ActiveFedora GlobalID still finds a rewritten
    # entity.
    #
    # Run {.rewrite_legacy_global_ids} before disabling Wings: Wings is the
    # only source of the ActiveFedora names of models registered with it.
    #
    # @param resource [Valkyrie::Resource, nil] the resource the GlobalID is
    #   for, if the caller has it, to avoid loading it again
    def self.for_global_id(gid, resource: nil)
      find_by(proxy_for_global_id: gid.to_s) || entity_under_other_global_id(gid, resource)
    end

    ##
    # An entity is skipped when its GlobalID cannot be parsed, or when its
    # resource already has an entity under the proxy GlobalID, since
    # proxy_for_global_id is unique.
    #
    # @return [Hash] the number rewritten, and the GlobalIDs skipped
    def self.rewrite_legacy_global_ids
      result = { rewritten: 0, skipped: [] }
      where.not('proxy_for_global_id LIKE ?', "%/#{Hyrax::ValkyrieGlobalIdProxy}/%").find_each do |entity|
        legacy_gid = entity.proxy_for_global_id
        if rewrite_to_proxy_global_id(entity)
          result[:rewritten] += 1
        else
          result[:skipped] << legacy_gid
        end
      end
      result
    end

    ##
    # @param gid [GlobalID, URI::GID] the proxy GlobalID of the resource
    # @param resource [Valkyrie::Resource]
    def self.destroy_all_for(gid, resource:)
      where(proxy_for_global_id: [gid.to_s, *legacy_global_ids_for(resource, gid)]).destroy_all
    end

    def self.rewrite_to_proxy_global_id(entity)
      proxy_gid = proxy_global_id_for(URI::GID.parse(entity.proxy_for_global_id)).to_s
      return false if exists?(proxy_for_global_id: proxy_gid)

      entity.proxy_for_global_id = proxy_gid
      entity.save(validate: false)
    rescue URI::Error, ActiveRecord::RecordNotUnique
      false
    end

    def self.entity_under_other_global_id(gid, resource)
      return find_by(proxy_for_global_id: proxy_global_id_for(gid).to_s) unless proxy_global_id?(gid)

      resource = Hyrax.query_service.find_by(id: gid.model_id) unless resource.is_a?(Valkyrie::Resource)
      entity = find_by(proxy_for_global_id: legacy_global_ids_for(resource, gid))
      return if entity.nil?

      entity.proxy_for_global_id = gid.to_s
      entity.save(validate: false)
      entity
    rescue Valkyrie::Persistence::ObjectNotFoundError
      nil
    rescue ActiveRecord::RecordNotUnique
      find_by(proxy_for_global_id: gid.to_s)
    end

    ##
    # A model with no ActiveFedora class was stored under Wings' name for it,
    # e.g. Wings(Monograph), which is built here so it is found even once Wings
    # is no longer loaded.
    def self.legacy_global_ids_for(resource, gid)
      model_names = [resource.internal_resource]
      model_names << "Wings(#{resource.internal_resource})" unless resource.internal_resource.start_with?('Wings(')
      model_names << Wings::ModelRegistry.lookup(resource.class).name if defined?(Wings::ModelRegistry)
      model_names.compact.uniq.map do |model_name|
        URI::GID.build(app: gid.app, model_name: model_name, model_id: gid.model_id).to_s
      end
    end

    def self.proxy_global_id?(gid)
      gid.model_name == Hyrax::ValkyrieGlobalIdProxy.to_s
    end

    def self.proxy_global_id_for(gid)
      URI::GID.build(app: gid.app, model_name: Hyrax::ValkyrieGlobalIdProxy.to_s, model_id: gid.model_id)
    end
    private_class_method :entity_under_other_global_id, :legacy_global_ids_for, :rewrite_to_proxy_global_id,
                         :proxy_global_id?, :proxy_global_id_for

    def workflow_state_name
      workflow_state&.name
    end

    # Defines the method #workflow_name
    delegate :name, to: :workflow, prefix: :workflow

    ##
    # @return [Object] the thing this +Entity+ represents.
    def proxy_for
      @proxy_for ||= GlobalID::Locator.locate(proxy_for_global_id)
    end
  end
end
