# frozen_string_literal: true
RSpec.describe Sipity::Entity, type: :model, valkyrie_adapter: :test_adapter do
  subject(:entity) { described_class.new }

  describe 'database configuration' do
    subject { described_class }

    its(:column_names) { is_expected.to include("proxy_for_global_id") }
    its(:column_names) { is_expected.to include("workflow_id") }
    its(:column_names) { is_expected.to include("workflow_state_id") }
  end

  describe 'delegations' do
    it { is_expected.to delegate_method(:workflow_state_name).to(:workflow_state).as(:name) }
    it { is_expected.to delegate_method(:workflow_name).to(:workflow).as(:name) }
  end

  describe '#proxy_for' do
    subject(:entity) { described_class.new(proxy_for_global_id: Hyrax::GlobalID(work).to_s) }
    let(:work)       { valkyrie_create(:hyrax_work) }

    it 'will retrieve based on a GlobalID of the object' do
      expect(entity.proxy_for).to eq(work)
    end
  end

  describe '.for_global_id' do
    let(:workflow_state) { create(:workflow_state) }

    def create_entity_for(gid)
      described_class.create!(proxy_for_global_id: gid.to_s,
                              workflow_state: workflow_state,
                              workflow: workflow_state.workflow)
    end

    def gid_for(model_name, id)
      URI::GID.build(app: GlobalID.app, model_name: model_name, model_id: id.to_s)
    end

    context 'in an ActiveFedora app', :active_fedora, valkyrie_adapter: :wings_adapter do
      let(:resource) { valkyrie_create(:hyrax_work) }
      let!(:entity) { create_entity_for(Hyrax::GlobalID(resource)) }

      it 'finds the entity by the work GlobalID' do
        expect(described_class.for_global_id(Hyrax::GlobalID(resource))).to eq entity
      end

      it 'finds the entity by a proxy GlobalID and moves it to the proxy GlobalID' do
        proxy_gid = Hyrax::ValkyrieGlobalIdProxy.new(resource: resource).to_global_id

        expect(described_class.for_global_id(proxy_gid, resource: resource)).to eq entity
        expect(entity.reload.proxy_for_global_id).to eq proxy_gid.to_s
        expect(described_class.for_global_id(Hyrax::GlobalID(resource))).to eq entity
      end
    end

    context 'in an app transitioning to Valkyrie', :active_fedora, valkyrie_adapter: :freyja_adapter do
      before { allow(Hyrax.config).to receive(:valkyrie_transition?).and_return(true) }

      context 'with a migrated work whose entity has its ActiveFedora GlobalID' do
        let(:resource) { valkyrie_create(:hyrax_work) }
        let(:legacy_gid) { gid_for('Hyrax::Test::SimpleWorkLegacy', resource.id) }
        let!(:entity) { create_entity_for(legacy_gid) }

        it 'finds the entity and moves it to the Valkyrie GlobalID' do
          expect(described_class.for_global_id(Hyrax::GlobalID(resource))).to eq entity
          expect(entity.reload.proxy_for_global_id).to eq Hyrax::GlobalID(resource).to_s
          expect(entity.proxy_for).to eq resource
        end

        it 'still finds the moved entity by its ActiveFedora GlobalID' do
          described_class.for_global_id(Hyrax::GlobalID(resource))

          expect(described_class.for_global_id(legacy_gid)).to eq entity
        end
      end

      context 'with a migrated work whose model has no ActiveFedora class' do
        let(:resource) { valkyrie_create(:monograph) }
        let!(:entity) { create_entity_for(gid_for('Wings(Monograph)', resource.id)) }

        it 'finds the entity under its Wings GlobalID and moves it to the Valkyrie GlobalID' do
          expect(described_class.for_global_id(Hyrax::GlobalID(resource))).to eq entity
          expect(entity.reload.proxy_for_global_id).to eq Hyrax::GlobalID(resource).to_s
        end
      end

      context 'with a work not yet migrated' do
        let(:work) { create(:generic_work) }
        let!(:entity) { create_entity_for(gid_for('GenericWork', work.id)) }

        it 'finds the entity by a proxy GlobalID and moves it to the proxy GlobalID' do
          proxy_gid = gid_for(Hyrax::ValkyrieGlobalIdProxy.to_s, work.id)

          expect(described_class.for_global_id(proxy_gid)).to eq entity
          expect(entity.reload.proxy_for_global_id).to eq proxy_gid.to_s
          expect(entity.proxy_for.id.to_s).to eq work.id
          expect(described_class.for_global_id(gid_for('GenericWork', work.id))).to eq entity
        end
      end
    end

    context 'in an app that has never used Fedora', valkyrie_adapter: :postgres_adapter do
      let(:resource) { valkyrie_create(:hyrax_work) }

      it 'finds the entity by the Valkyrie GlobalID' do
        entity = create_entity_for(Hyrax::GlobalID(resource))

        expect(described_class.for_global_id(Hyrax::GlobalID(resource))).to eq entity
      end

      it 'finds an entity stored under the model name and moves it to the Valkyrie GlobalID' do
        entity = create_entity_for(gid_for(resource.internal_resource, resource.id))

        expect(described_class.for_global_id(Hyrax::GlobalID(resource))).to eq entity
        expect(entity.reload.proxy_for_global_id).to eq Hyrax::GlobalID(resource).to_s
      end

      it 'finds an entity stored under its Wings GlobalID and moves it to the Valkyrie GlobalID' do
        monograph = valkyrie_create(:monograph)
        entity = create_entity_for(gid_for('Wings(Monograph)', monograph.id))

        expect(described_class.for_global_id(Hyrax::GlobalID(monograph))).to eq entity
        expect(entity.reload.proxy_for_global_id).to eq Hyrax::GlobalID(monograph).to_s
      end

      it 'is nil for a resource that does not exist' do
        expect(described_class.for_global_id(gid_for(Hyrax::ValkyrieGlobalIdProxy.to_s, 'missing-id'))).to be_nil
      end

      it 'moves a legacy entity whose workflow no longer exists' do
        entity = create_entity_for(gid_for(resource.internal_resource, resource.id))
        entity.workflow_id = -1
        entity.save(validate: false)

        expect(described_class.for_global_id(Hyrax::GlobalID(resource))).to eq entity
        expect(entity.reload.proxy_for_global_id).to eq Hyrax::GlobalID(resource).to_s
      end

      it 'returns the proxy entity created while moving a legacy entity' do
        create_entity_for(gid_for(resource.internal_resource, resource.id))
        proxy_entity = nil
        allow_any_instance_of(described_class).to receive(:save) do
          proxy_entity = create_entity_for(Hyrax::GlobalID(resource))
          raise ActiveRecord::RecordNotUnique
        end

        expect(described_class.for_global_id(Hyrax::GlobalID(resource))).to eq proxy_entity
      end
    end
  end

  describe '.rewrite_legacy_global_ids' do
    let(:workflow_state) { create(:workflow_state) }

    def create_entity(gid)
      described_class.create!(proxy_for_global_id: gid,
                              workflow_state: workflow_state,
                              workflow: workflow_state.workflow)
    end

    def proxy_gid(id)
      "gid://#{GlobalID.app}/Hyrax::ValkyrieGlobalIdProxy/#{id}"
    end

    it 'rewrites ActiveFedora and Wings GlobalIDs to the proxy GlobalID' do
      work = create_entity("gid://#{GlobalID.app}/GenericWork/af1")
      monograph = create_entity("gid://#{GlobalID.app}/Wings(Monograph)/wings1")

      expect(described_class.rewrite_legacy_global_ids).to eq(rewritten: 2, skipped: [])
      expect(work.reload.proxy_for_global_id).to eq proxy_gid('af1')
      expect(monograph.reload.proxy_for_global_id).to eq proxy_gid('wings1')
    end

    it 'leaves proxy GlobalIDs alone' do
      entity = create_entity(proxy_gid('valkyrie1'))

      expect(described_class.rewrite_legacy_global_ids).to eq(rewritten: 0, skipped: [])
      expect(entity.reload.proxy_for_global_id).to eq proxy_gid('valkyrie1')
    end

    it 'skips a legacy GlobalID whose resource already has a proxy entity' do
      legacy = "gid://#{GlobalID.app}/GenericWork/dup1"
      create_entity(legacy)
      create_entity(proxy_gid('dup1'))

      expect(described_class.rewrite_legacy_global_ids).to eq(rewritten: 0, skipped: [legacy])
    end

    it 'skips a GlobalID it cannot parse and rewrites the rest' do
      create_entity('not a global id')
      create_entity("gid://#{GlobalID.app}/GenericWork/af2")

      expect(described_class.rewrite_legacy_global_ids).to eq(rewritten: 1, skipped: ['not a global id'])
    end

    it 'reports the legacy GlobalID when a proxy entity is created during the rewrite' do
      legacy = "gid://#{GlobalID.app}/GenericWork/race1"
      create_entity(legacy)
      allow_any_instance_of(described_class).to receive(:save).and_raise(ActiveRecord::RecordNotUnique)

      expect(described_class.rewrite_legacy_global_ids).to eq(rewritten: 0, skipped: [legacy])
    end
  end

  describe '.destroy_all_for' do
    let(:resource) { valkyrie_create(:hyrax_work) }
    let(:workflow_state) { create(:workflow_state) }
    let(:proxy_gid) { Hyrax::ValkyrieGlobalIdProxy.new(resource: resource).to_global_id }

    before do
      ["gid://#{GlobalID.app}/#{resource.internal_resource}/#{resource.id}", proxy_gid.to_s].each do |gid|
        described_class.create!(proxy_for_global_id: gid, workflow_state: workflow_state, workflow: workflow_state.workflow)
      end
    end

    it 'destroys the entities under the proxy and legacy GlobalIDs' do
      expect { described_class.destroy_all_for(proxy_gid, resource: resource) }
        .to change { described_class.count }.by(-2)
    end

    context 'with a work whose model has no ActiveFedora class', valkyrie_adapter: :postgres_adapter do
      let(:resource) { valkyrie_create(:monograph) }

      it 'destroys the entity under its Wings GlobalID' do
        described_class.create!(proxy_for_global_id: "gid://#{GlobalID.app}/Wings(Monograph)/#{resource.id}",
                                workflow_state: workflow_state, workflow: workflow_state.workflow)

        expect { described_class.destroy_all_for(proxy_gid, resource: resource) }
          .to change { described_class.count }.by(-3)
      end
    end
  end
end
