# frozen_string_literal: true
RSpec.describe Sipity do
  describe '.Agent' do
    it 'will convert a Sipity::Agent' do
      object = Sipity::Agent.new
      expect(described_class.Agent(object)).to eq(object)
    end

    it 'will convert an object that responds to #to_sipity_agent' do
      object = double(to_sipity_agent: :a_sipity_agent)
      expect(described_class.Agent(object)).to eq(:a_sipity_agent)
    end

    it 'will raise an exception if it cannot convert the given object' do
      expect { described_class.Agent(double) }
        .to raise_error(Sipity::ConversionError)
    end
  end

  describe '.Entity' do
    context "with a Sipity::Entity" do
      let(:object) { Sipity::Entity.new }

      it { expect(described_class.Entity(object)).to eq object }
    end

    # NOTE: Since this is testing an ActiveFedora object parsed into a Valkyrie object, this has been marked as
    #   ActiveFedora-only.
    context "with a Sipity::Entity that doesn't match the globalID for a valkyrie object", :active_fedora do
      let(:object) { FactoryBot.create(:generic_work, id: '9999').valkyrie_resource }
      let(:workflow_state) { create(:workflow_state) }
      let!(:entity) do
        Sipity::Entity.create(proxy_for_global_id: "gid://#{GlobalID.app}/GenericWork/9999",
                              workflow_state: workflow_state,
                              workflow: workflow_state.workflow)
      end

      it { expect(described_class.Entity(object)).to eq entity }
    end

    context "with a Sipity::Comment" do
      let(:object) { Sipity::Comment.new(entity: entity) }
      let(:entity) { Sipity::Entity.new }

      it { expect(described_class.Entity(object)).to eq entity }
    end

    context "with a SolrDocument" do
      let(:object) { SolrDocument.new(id: '9999', has_model_ssim: ["GenericWork"]) }
      let(:workflow_state) { FactoryBot.create(:workflow_state) }
      let!(:entity) do
        gid_class_string = if GenericWork < Valkyrie::Resource
                             "Hyrax::ValkyrieGlobalIdProxy"
                           else
                             "GenericWork"
                           end

        Sipity::Entity.create(proxy_for_global_id: "gid://#{GlobalID.app}/#{gid_class_string}/9999",
                              workflow_state: workflow_state,
                              workflow: workflow_state.workflow)
      end

      it { expect(described_class.Entity(object)).to eq entity }
    end

    context "with a SolrDocument for an ActiveFedora work not yet migrated to Valkyrie",
            :active_fedora, valkyrie_adapter: :freyja_adapter do
      let(:work) { FactoryBot.create(:generic_work) }
      let(:object) { SolrDocument.new(id: work.id, has_model_ssim: ["GenericWork"]) }
      let(:workflow_state) { FactoryBot.create(:workflow_state) }
      let!(:entity) do
        Sipity::Entity.create(proxy_for_global_id: "gid://#{GlobalID.app}/GenericWork/#{work.id}",
                              workflow_state: workflow_state,
                              workflow: workflow_state.workflow)
      end

      before do
        allow(Hyrax.config).to receive(:valkyrie_transition?).and_return(true)
        allow(Valkyrie.config).to receive(:resource_class_resolver)
          .and_return(->(name) { name == "GenericWork" ? GenericWorkResource : name.constantize })
      end

      it { expect(described_class.Entity(object)).to eq entity }
    end

    context "with a Valkyrie resource whose Sipity::Entity was stored under its model name",
            valkyrie_adapter: :postgres_adapter do
      let(:object) { valkyrie_create(:hyrax_work) }
      let(:workflow_state) { create(:workflow_state) }
      let!(:entity) do
        Sipity::Entity.create(proxy_for_global_id: "gid://#{GlobalID.app}/#{object.internal_resource}/#{object.id}",
                              workflow_state: workflow_state,
                              workflow: workflow_state.workflow)
      end

      it { expect(described_class.Entity(object)).to eq entity }
    end

    context "with a SolrDocument for a Valkyrie resource whose Sipity::Entity was stored under its model name",
            valkyrie_adapter: :postgres_adapter do
      let(:resource) { valkyrie_create(:hyrax_work) }
      let(:object) { SolrDocument.new(id: resource.id.to_s, has_model_ssim: [resource.class.name]) }
      let(:workflow_state) { create(:workflow_state) }
      let!(:entity) do
        Sipity::Entity.create(proxy_for_global_id: "gid://#{GlobalID.app}/#{resource.internal_resource}/#{resource.id}",
                              workflow_state: workflow_state,
                              workflow: workflow_state.workflow)
      end

      it { expect(described_class.Entity(object)).to eq entity }
    end

    context "with a GlobalID for a Valkyrie resource that does not exist" do
      let(:object) do
        URI::GID.build(app: GlobalID.app, model_name: Hyrax::ValkyrieGlobalIdProxy.to_s, model_id: 'missing-id')
      end

      it 'raises a conversion error' do
        expect { described_class.Entity(object) }.to raise_error Sipity::ConversionError
      end
    end

    context 'a Work' do
      let(:workflow_state) { create(:workflow_state) }

      it 'will raise an conversion error if an id has not been assigned' do
        object = build(:hyrax_work)

        expect { described_class.Entity(object) }
          .to raise_error Sipity::ConversionError
      end

      it 'raises a conversion error when there is no matching entity' do
        object = valkyrie_create(:hyrax_work)

        expect { described_class.Entity(object) }
          .to raise_error Sipity::ConversionError
      end

      it 'gives a matching entity' do
        object = valkyrie_create(:hyrax_work)

        entity = Sipity::Entity.create(proxy_for_global_id: Hyrax::GlobalID(object).to_s,
                                       workflow_state: workflow_state,
                                       workflow: workflow_state.workflow)

        expect(described_class.Entity(object)).to eq entity
      end
    end

    it 'will return the to_sipity_entity if the object responds to that method' do
      object = double(to_sipity_entity: :processing_entity)
      expect(described_class.Entity(object)).to eq(:processing_entity)
    end

    it 'will raise an error if it cannot convert' do
      expect { described_class.Entity(nil) }
        .to raise_error Sipity::ConversionError
    end

    it "doesn't build debug strings when the logger's level is above debug" do
      object = Sipity::Entity.new
      quiet_logger = Logger.new(StringIO.new).tap { |l| l.level = Logger::INFO }
      allow(Hyrax).to receive(:logger).and_return(quiet_logger)
      expect(object).not_to receive(:inspect)
      described_class.Entity(object)
    end
  end

  describe '.Role' do
    it "converts Sipity::Role" do
      object = Sipity::Role.new
      expect(described_class.Role(object)).to eq object
    end

    it "converts a #to_sipity_role object" do
      object = double(to_sipity_role: Sipity::Role.new)
      expect(described_class.Role(object)).to eq object.to_sipity_role
    end

    it "converts a string to a Sipity::Role if there exists a Sipity::Role with a name equal to the string" do
      Sipity::Role.find_or_create_by!(name: 'hello')
      expect(described_class.Role('hello')).to be_a(Sipity::Role)
    end

    it "creates a new role if given a string and no Sipity::Role exists with that name" do
      expect { described_class.Role('new_role_name') }.to change { Sipity::Role.count }.by(1)
    end

    it "converts a base object with composed attributes delegator" do
      base_object = Sipity::Role.new
      expect(described_class.Role(base_object)).to eq(base_object)
    end

    it 'does not convert an arbitrary object' do
      expect { described_class.Role(double) }.to raise_error(Sipity::ConversionError)
    end
  end

  describe '.WorkflowAction' do
    let(:workflow_id) { 1 }
    let(:action) { Sipity::WorkflowAction.new(id: 4, name: 'show', workflow_id: workflow_id) }

    context "with workflow_id and action's workflow_id matching" do
      it 'will return the object if it is a Sipity::WorkflowAction' do
        expect(described_class.WorkflowAction(action, workflow_id)).to eq(action)
      end

      it 'will return the object if it responds to #to_sipity_action' do
        object = double(to_sipity_action: action)
        expect(described_class.WorkflowAction(object, workflow_id)).to eq(action)
      end

      it 'will raise an error if it cannot convert the object' do
        object = double
        expect { described_class.WorkflowAction(object, workflow_id) }
          .to raise_error(Sipity::ConversionError)
      end

      it 'will use a found action based on the given string and workflow_id' do
        expect(Sipity::WorkflowAction).to receive(:find_by).and_return(action)
        expect(described_class.WorkflowAction(action.name, workflow_id)).to eq(action)
      end

      context "when the WorkflowAction can not be found" do
        it 'will raise an error' do
          expect(Sipity::WorkflowAction).to receive(:find_by).and_return(nil)
          expect { described_class.WorkflowAction(action.name, workflow_id) }
            .to raise_error(Sipity::ConversionError)
        end
      end
    end

    context "with mismatching workflow_id and action's workflow_id" do
      it "will fail an error if the scope's workflow_id is different than the actions" do
        expect { described_class.WorkflowAction(action, workflow_id + 1) }
          .to raise_error(Sipity::ConversionError)
      end
    end
  end

  describe '.WorkflowId' do
    let(:workflow) { FactoryBot.create(:workflow) }

    it 'casts a workflow to its id' do
      expect(described_class.WorkflowId(workflow)).to eq workflow.id
    end

    it 'casts an object with a workflow_id to that id' do
      entity = FactoryBot.create(:sipity_entity, workflow: workflow)

      expect(described_class.WorkflowId(entity)).to eq workflow.id
    end
  end

  describe '.WorkflowState' do
    let(:workflow_state) { Sipity::WorkflowState.new(id: 1, name: 'hello') }
    let(:workflow) { create(:workflow) }

    it 'will convert a Sipity::WorkflowState' do
      expect(described_class.WorkflowState(workflow_state, workflow))
        .to eq workflow_state
    end

    it 'will convert a string based on scope' do
      state = create(:workflow_state, workflow_id: workflow.id, name: 'hello')

      expect(described_class.WorkflowState('hello', workflow))
        .to eq state
    end

    it 'will attempt convert a string based on scope' do
      expect { described_class.WorkflowState('missing', workflow) }
        .to raise_error(Sipity::ConversionError)
    end
  end
end
