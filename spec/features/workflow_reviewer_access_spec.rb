# frozen_string_literal: true
RSpec.describe 'Reviewing a private work in a mediated workflow', type: :feature do
  let(:depositor) { create(:user) }
  let(:approver) { create(:user) }
  let(:admin_set) { valkyrie_create(:hyrax_admin_set) }
  let(:permission_template) { create(:permission_template, source_id: admin_set.id) }
  let(:workflow) { Sipity::Workflow.find_by!(name: 'review_access', permission_template: permission_template) }
  let(:mediated_workflow) do
    {
      workflows: [
        {
          name: 'review_access',
          label: 'One-step mediated deposit workflow',
          actions: [
            { name: 'deposit', from_states: [], transition_to: 'pending_review' },
            { name: 'approve', from_states: [{ names: ['pending_review'], roles: ['approving'] }],
              transition_to: 'deposited', methods: ['Hyrax::Workflow::ActivateObject'] },
            { name: 'request_changes', from_states: [{ names: ['pending_review'], roles: ['approving'] }],
              transition_to: 'changes_required' },
            { name: 'request_review', from_states: [{ names: ['changes_required'], roles: ['depositing'] }],
              transition_to: 'pending_review' },
            { name: 'comment_only', from_states: [{ names: ['pending_review'], roles: ['approving'] }] }
          ]
        }
      ]
    }
  end
  let(:file_set) { valkyrie_create(:hyrax_file_set, title: ['scan.pdf'], depositor: depositor.user_key, read_users: [depositor.user_key]) }
  let(:work) do
    valkyrie_create(:monograph, title: ['Pending thesis'], depositor: depositor.user_key, admin_set_id: admin_set.id,
                                state: Hyrax::ResourceStatus::INACTIVE, read_users: [depositor.user_key], members: [file_set])
  end

  before do
    Hyrax::Workflow::WorkflowImporter.generate_from_hash(data: mediated_workflow, permission_template: permission_template)
    workflow.update!(active: true)
    Hyrax::Workflow::PermissionGenerator.call(roles: 'approving', workflow: workflow, agents: approver)
    Hyrax::Workflow::WorkflowFactory.create(work, {}, depositor)
  end

  it 'lets an approver who has no other access open the work and approve it' do
    login_as(approver, scope: :user)
    visit hyrax_monograph_path(work)

    expect(page).to have_content('Pending thesis')
    page.choose('workflow_action[name]', option: 'approve')
    page.within('.workflow-comments') { page.click_on('Submit') }

    expect(Sipity::Entity(work).reload.workflow_state_name).to eq 'deposited'
    expect(page).to have_current_path(hyrax.admin_workflows_path)
    expect(page).to have_content('The Monograph has been updated.')
  end

  it 'returns an approver to the work after a comment' do
    login_as(approver, scope: :user)
    visit hyrax_monograph_path(work)

    page.choose('workflow_action[name]', option: 'comment_only')
    page.within('.workflow-comments') do
      page.fill_in('workflow_action_comment', with: 'Please check the abstract.')
      page.click_on('Submit')
    end

    expect(page).to have_current_path(hyrax_monograph_path(work))
    expect(page).to have_content('Please check the abstract.')
  end

  it "lists the work's file for the approver without showing its title" do
    login_as(approver, scope: :user)
    visit hyrax_monograph_path(work)

    expect(page).to have_css('table.related-files', text: 'File')
    expect(page).not_to have_content('scan.pdf')
  end

  it "keeps the work's file manager closed to the approver" do
    login_as(approver, scope: :user)
    visit file_manager_hyrax_monograph_path(work)

    expect(page).to have_content('The monograph you have tried to access is private')
    expect(page).not_to have_content('scan.pdf')
  end

  it "keeps the work's IIIF manifest closed to the approver" do
    login_as(approver, scope: :user)
    visit manifest_hyrax_monograph_path(work, format: :json)

    expect(page.status_code).to eq 403
    expect(page.body).not_to include('Pending thesis')
  end

  it "keeps the work private from a depositor of the admin set who did not deposit it" do
    other_depositor = create(:user)
    Hyrax::Workflow::PermissionGenerator.call(roles: 'depositing', workflow: workflow, agents: other_depositor)
    Sipity::Entity(work).update!(workflow_state: workflow.workflow_states.find_by!(name: 'changes_required'))

    login_as(other_depositor, scope: :user)
    visit hyrax_monograph_path(work)

    expect(page).to have_content('The page you have tried to access is private')
  end
end
