# frozen_string_literal: true
RSpec.describe 'hyrax/collections/_bookmark_control.html.erb', type: :view do
  let(:document) { SolrDocument.new(id: 'w1', has_model_ssim: ['GenericWork']) }

  before do
    allow(view).to receive_messages(current_or_guest_user: build(:user), bookmarked?: false)
  end

  it "renders the toggle Blacklight's script turns into a checkbox, posting to the app's bookmarks" do
    render 'hyrax/collections/bookmark_control', document: document

    expect(rendered).to have_css("form.bookmark-toggle[action='#{main_app.bookmark_path(document)}'][data-doc-id='w1']")
  end
end
