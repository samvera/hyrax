# frozen_string_literal: true

RSpec.describe MigrateSipityEntityJob, :active_fedora, valkyrie_adapter: :freyja_adapter do
  let(:resource) { valkyrie_create(:hyrax_work) }
  let(:workflow_state) { create(:workflow_state) }
  let!(:entity) do
    Sipity::Entity.create!(proxy_for_global_id: "gid://#{GlobalID.app}/Hyrax::Test::SimpleWorkLegacy/#{resource.id}",
                           workflow_state: workflow_state,
                           workflow: workflow_state.workflow)
  end

  before { allow(Hyrax.config).to receive(:valkyrie_transition?).and_return(true) }

  it 'moves the entity of a migrated work to its Valkyrie GlobalID' do
    described_class.perform_now(id: resource.id.to_s)

    expect(entity.reload.proxy_for_global_id).to eq Hyrax::GlobalID(resource).to_s
  end
end
