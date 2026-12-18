# frozen_string_literal: true
module Hyrax
  module Workflow
    ##
    # The workflows defined in the files {WorkflowImporter} loads.
    class WorkflowDefinitions
      class MissingWorkflowError < Sipity::StateError; end

      ##
      # Checked before an admin set is saved, so that one is never left without
      # the workflow it activates.
      #
      # @param name [String]
      # @raise [MissingWorkflowError] unless a workflow file defines a workflow named +name+
      def self.ensure_defined!(name:)
        names = workflow_names
        return if names.include?(name)

        raise MissingWorkflowError, "No workflow named \"#{name}\" is defined in #{WorkflowImporter.path_to_workflow_files}. " \
                                    "Add it there, or set Hyrax.config.default_active_workflow_name to one of: " \
                                    "#{names.join(', ').presence || '(none found)'}"
      end

      ##
      # A file that is not a valid workflow definition is skipped; the importer
      # reports it when it loads the workflows.
      #
      # @return [Array<String>]
      def self.workflow_names
        Dir.glob(WorkflowImporter.path_to_workflow_files).flat_map { |path| names_in(path) }
      end

      def self.names_in(path)
        data = JSON.parse(File.read(path))
        workflows = data['workflows'] if data.is_a?(Hash)
        Array(workflows).filter_map { |workflow| workflow['name'] if workflow.is_a?(Hash) }
      rescue JSON::ParserError
        []
      end
      private_class_method :names_in
    end
  end
end
