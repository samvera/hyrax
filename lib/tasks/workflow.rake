# frozen_string_literal: true
namespace :hyrax do
  namespace :workflow do
    desc "Load workflow configuration into the database"
    task load: :environment do
      logger = Hyrax.logger || Logger.new(STDOUT, level: Logger::DEBUG)
      Hyrax::Workflow::WorkflowImporter.load_workflows(logger: logger)
      errors = Hyrax::Workflow::WorkflowImporter.load_errors
      abort("Failed to process all workflows:\n  #{errors.join('\n  ')}") unless errors.empty?
    end

    desc "Rewrite Sipity entities stored under ActiveFedora GlobalIDs to the Valkyrie proxy GlobalID"
    task rewrite_entity_global_ids: :environment do
      result = Sipity::Entity.rewrite_legacy_global_ids
      puts "Rewrote #{result[:rewritten]} Sipity entities."
      next if result[:skipped].empty?

      puts "Skipped #{result[:skipped].count} that could not be parsed or already have an entity under the proxy GlobalID:"
      result[:skipped].each { |gid| puts "  #{gid}" }
    end
  end
end
