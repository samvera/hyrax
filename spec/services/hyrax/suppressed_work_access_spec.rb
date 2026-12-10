# frozen_string_literal: true
RSpec.describe Hyrax::SuppressedWorkAccess do
  describe '.viewable_by?' do
    subject { described_class.viewable_by?(document: document, user: user) }

    let(:user) { FactoryBot.create(:user) }
    let(:document) { SolrDocument.new(id: 'abc123', Hyrax::DepositSearchBuilder.depositor_field => depositors) }
    let(:depositors) { ['someone.else@example.com'] }
    let(:workflow_actions) { [] }

    before do
      allow(Hyrax::Workflow::PermissionQuery)
        .to receive(:scope_permitted_workflow_actions_available_for_current_state)
        .with(user: user, entity: document)
        .and_return(workflow_actions)
    end

    context 'when the user deposited the work' do
      let(:depositors) { [user.user_key] }

      it { is_expected.to be true }
    end

    context 'when the user can take a workflow action on the work' do
      let(:workflow_actions) { [instance_double(Sipity::WorkflowAction)] }

      it { is_expected.to be true }
    end

    context 'when the user neither deposited the work nor can take a workflow action' do
      it { is_expected.to be false }
    end

    context 'when there is no user and the work has no recorded depositor' do
      let(:user) { nil }
      let(:depositors) { nil }

      it { is_expected.to be false }
    end

    context 'when the work has no workflow entity' do
      before do
        allow(Hyrax::Workflow::PermissionQuery)
          .to receive(:scope_permitted_workflow_actions_available_for_current_state)
          .and_raise(Sipity::ConversionError.new(document))
      end

      it { is_expected.to be false }
    end
  end

  describe '.restricted?' do
    subject { described_class.restricted?(document: document, ability: ability) }

    let(:user) { FactoryBot.create(:user) }
    let(:ability) { instance_double(Ability, current_user: user) }
    let(:document) { SolrDocument.new(id: 'abc123', suppressed_bsi: suppressed) }
    let(:suppressed) { true }
    let(:can_read) { true }
    let(:can_edit) { false }
    let(:viewer) { false }

    before do
      allow(ability).to receive(:can?).with(:read, document).and_return(can_read)
      allow(ability).to receive(:can?).with(:edit, document).and_return(can_edit)
      allow(described_class).to receive(:viewable_by?).with(document: document, user: user).and_return(viewer)
    end

    context 'when the work is suppressed and the user may only read it' do
      it { is_expected.to be true }
    end

    context 'when the user may view the suppressed work' do
      let(:viewer) { true }

      it { is_expected.to be false }
    end

    context 'when the user may edit the work' do
      let(:can_edit) { true }

      it { is_expected.to be false }
    end

    context 'when the user may not read the work' do
      let(:can_read) { false }

      it { is_expected.to be false }
    end

    context 'when the work is not suppressed' do
      let(:suppressed) { false }

      it 'does not check who may view a suppressed work' do
        expect(subject).to be false
        expect(described_class).not_to have_received(:viewable_by?)
      end
    end
  end
end
