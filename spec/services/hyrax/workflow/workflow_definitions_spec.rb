# frozen_string_literal: true
RSpec.describe Hyrax::Workflow::WorkflowDefinitions do
  describe '.ensure_defined!' do
    it 'accepts a workflow defined in the workflow files' do
      expect { described_class.ensure_defined!(name: 'default') }.not_to raise_error
    end

    it 'names the missing workflow and the workflows that were found' do
      expect { described_class.ensure_defined!(name: 'missing_workflow') }
        .to raise_error(described_class::MissingWorkflowError, /missing_workflow.*default/m)
    end

    it 'skips a workflow file whose workflows are not a list of workflows' do
      Dir.mktmpdir do |dir|
        File.write(File.join(dir, 'null.json'), { workflows: nil }.to_json)
        File.write(File.join(dir, 'list.json'), [{ name: 'default' }].to_json)
        File.write(File.join(dir, 'strings.json'), { workflows: ['default'] }.to_json)
        File.write(File.join(dir, 'default.json'), { workflows: [{ name: 'default' }] }.to_json)
        allow(Hyrax::Workflow::WorkflowImporter).to receive(:path_to_workflow_files).and_return(File.join(dir, '*.json'))

        expect { described_class.ensure_defined!(name: 'default') }.not_to raise_error
      end
    end

    it 'skips a workflow file that is not valid JSON' do
      Dir.mktmpdir do |dir|
        File.write(File.join(dir, 'broken.json'), '{ not json')
        File.write(File.join(dir, 'default.json'), { workflows: [{ name: 'default' }] }.to_json)
        allow(Hyrax::Workflow::WorkflowImporter).to receive(:path_to_workflow_files).and_return(File.join(dir, '*.json'))

        expect { described_class.ensure_defined!(name: 'default') }.not_to raise_error
      end
    end
  end
end
