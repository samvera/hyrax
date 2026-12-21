# frozen_string_literal: true

module Hyrax
  ##
  # Finds what interrupted work deletions leave behind: file sets that no
  # work lists as a member, index documents for works and file sets that are
  # no longer in the repository, and workflow entities for objects that are
  # no longer in the repository. Only reports them unless +delete+ is true.
  #
  # A file set is saved before its work's member_ids are, so one changed
  # within +min_age+ may belong to an upload still in progress and is skipped,
  # as is a workflow entity changed within +min_age+.
  #
  # Only a not-found answer from the query service counts as gone: when a
  # lookup raises anything else, what refers to the object is kept. If a work
  # or file set cannot be loaded during the file set scan, the scan is skipped.
  #
  # @example
  #   Hyrax::OrphanCleanupService.new(delete: true).call
  #   # => { file_set_ids: ['abc'], failed_file_set_ids: [], index_ids: ['def'],
  #   #      entity_global_ids: ['gid://app/Hyrax::ValkyrieGlobalIdProxy/ghi'] }
  class OrphanCleanupService
    BATCH_SIZE = 500

    def initialize(delete: false, user: nil, min_age: 1.day, logger: Hyrax.logger)
      @delete = delete
      @user = user
      @min_age = min_age
      @logger = logger
    end

    # @return [Hash{Symbol => Array<String>}] ids of the orphaned file sets
    #   found (or removed), those that could not be destroyed, the stray
    #   index documents, and the GlobalIDs of the orphaned workflow entities
    def call
      removed, failed = orphan_file_sets.partition { |file_set| remove_file_set(file_set) }
      index_ids = stray_index_ids
      remove_index_documents(index_ids)
      entities = orphan_entities
      remove_entities(entities)
      { file_set_ids: ids_of(removed), failed_file_set_ids: ids_of(failed), index_ids: index_ids,
        entity_global_ids: entities.map(&:proxy_for_global_id) }
    end

    private

    # Wings answers find_parents from Solr, so a work missing from the index
    # would make its file sets look orphaned; deleting them could not be undone.
    def orphan_file_sets
      return skip_file_sets_on_wings if wings?
      find_orphan_file_sets
    rescue StandardError => e
      # A work that cannot be loaded leaves its members unknown, so its file
      # sets would look orphaned.
      @logger.warn("Skipping the orphaned file set scan: it failed (#{e.class}: #{e.message})")
      []
    end

    def find_orphan_file_sets
      cutoff = @min_age.ago
      member_ids = work_member_ids
      valkyrie_classes(Hyrax::ModelRegistry.file_set_classes).flat_map do |model|
        Hyrax.query_service.find_all_of_model(model: model)
             .select { |file_set| file_set.updated_at < cutoff && member_ids.exclude?(file_set.id.to_s) }
             .select { |file_set| Hyrax.query_service.find_parents(resource: file_set).none? }
             .to_a
      end
    end

    def work_member_ids
      valkyrie_classes(Hyrax::ModelRegistry.work_classes).each_with_object(Set.new) do |model, ids|
        Hyrax.query_service.find_all_of_model(model: model).each { |work| ids.merge(work.member_ids.map(&:to_s)) }
      end
    end

    def valkyrie_classes(classes)
      classes.select { |model| model <= Valkyrie::Resource }
    end

    # Goddess adapters (Freyja, Frigg) query Wings as one of their services.
    def wings?
      return false unless defined?(Wings::Valkyrie::QueryService)
      [Hyrax.query_service, *Hyrax.query_service.try(:services)].any? { |service| service.is_a?(Wings::Valkyrie::QueryService) }
    end

    def skip_file_sets_on_wings
      @logger.warn('Skipping the orphaned file set scan: Wings finds parents through Solr, which is not reliable enough to delete by')
      []
    end

    def stray_index_ids
      missing = []
      batch = []
      Hyrax::SolrService.query_in_batches(stray_candidates_query, fl: 'id', sort: 'id asc', rows: BATCH_SIZE) do |hit|
        batch << hit.id
        next if batch.size < BATCH_SIZE
        missing.concat(missing_from_repository(batch))
        batch = []
      end
      missing.concat(missing_from_repository(batch))
    end

    def missing_from_repository(ids)
      return [] if ids.empty?
      ids - Hyrax.query_service.find_many_by_ids(ids: ids).map { |resource| resource.id.to_s }
    rescue StandardError
      ids.select { |id| missing?(id) }
    end

    def missing?(id)
      Hyrax.query_service.find_by(id: id)
      false
    rescue Valkyrie::Persistence::ObjectNotFoundError
      true
    rescue StandardError => e
      @logger.warn("Keeping what refers to #{id}: looking it up failed (#{e.class}: #{e.message})")
      false
    end

    def stray_candidates_query
      models = Hyrax::ModelRegistry.work_rdf_representations + Hyrax::ModelRegistry.file_set_rdf_representations
      "{!terms f=has_model_ssim}#{models.uniq.join(',')}"
    end

    # An entity is matched to its object by the GlobalID's model_id, so one
    # stored under an ActiveFedora model name is checked as well.
    def orphan_entities
      Sipity::Entity.where(updated_at: ...@min_age.ago).find_in_batches(batch_size: BATCH_SIZE).flat_map do |entities|
        by_object_id = entities.group_by { |entity| object_id_of(entity) }.except(nil)
        missing_from_repository(by_object_id.keys).flat_map { |id| by_object_id[id] }
      end
    end

    def object_id_of(entity)
      URI::GID.parse(entity.proxy_for_global_id).model_id
    rescue URI::Error
      nil
    end

    def remove_entities(entities)
      entities.each { |entity| @logger.info("#{@delete ? 'Destroying' : 'Found'} orphaned workflow entity #{entity.proxy_for_global_id}") }
      return unless @delete
      entities.each(&:destroy)
    end

    def remove_file_set(file_set)
      id = file_set.id.to_s
      @logger.info("#{@delete ? 'Destroying' : 'Found'} orphaned file set #{id}")
      return true unless @delete

      user = @user || ::User.system_user
      result = Hyrax::Transactions::Container['file_set.destroy']
               .with_step_args('file_set.remove_from_work' => { user: user }, 'file_set.delete' => { user: user })
               .call(file_set)
      @logger.error("Could not destroy orphaned file set #{id}: #{result.failure.inspect}") if result.failure?
      result.success?
    end

    def ids_of(resources)
      resources.map { |resource| resource.id.to_s }
    end

    def remove_index_documents(ids)
      ids.each { |id| @logger.info("#{@delete ? 'Removing' : 'Found'} stray index document #{id}") }
      return unless @delete
      ids.each_slice(BATCH_SIZE) { |batch| Hyrax::SolrService.delete(batch) }
    end
  end
end
