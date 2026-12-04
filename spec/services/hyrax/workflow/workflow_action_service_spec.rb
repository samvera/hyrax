# frozen_string_literal: true
RSpec.describe Hyrax::Workflow::WorkflowActionService do
  let(:user) { create(:user) }
  let(:workflow) { create(:workflow) }
  let(:pending_review) { create(:workflow_state, workflow: workflow, name: 'pending_review') }
  let(:deposited) { create(:workflow_state, workflow: workflow, name: 'deposited') }
  let(:action) { create(:workflow_action, workflow: workflow, name: 'approve', resulting_workflow_state: deposited) }

  before { create(:sipity_entity, proxy_for: work, workflow: workflow, workflow_state: pending_review) }

  describe '.run' do
    context 'with a Valkyrie work', valkyrie_adapter: :postgres_adapter do
      let(:work) { valkyrie_create(:hyrax_work) }

      it 'writes the new workflow state to the index' do
        with_live_indexing do
          described_class.run(subject: Hyrax::WorkflowActionInfo.new(work, user), action: action)

          expect(Hyrax::SolrService.query("id:#{work.id}").first['workflow_state_name_ssim']).to eq ['deposited']
        end
      end

      it 'indexes the work as the workflow methods saved it' do
        allow(Hyrax.index_adapter).to receive(:save)
        allow(Hyrax::Workflow::ActionTakenService).to receive(:handle_action_taken) do
          saved = Hyrax.query_service.find_by(id: work.id)
          saved.title = ['Title set by a workflow method']
          Hyrax.persister.save(resource: saved)
        end

        described_class.run(subject: Hyrax::WorkflowActionInfo.new(work, user), action: action)

        expect(Hyrax.index_adapter)
          .to have_received(:save).with(resource: have_attributes(title: ['Title set by a workflow method']))
      end
    end

    context 'with an ActiveFedora work', :active_fedora, valkyrie_adapter: :wings_adapter do
      let(:work) { create(:generic_work) }

      it 'updates the work in the index' do
        allow(work).to receive(:update_index)

        described_class.run(subject: Hyrax::WorkflowActionInfo.new(work, user), action: action)

        expect(work).to have_received(:update_index)
      end
    end
  end
end
