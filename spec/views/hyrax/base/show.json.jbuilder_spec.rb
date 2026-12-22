# frozen_string_literal: true
RSpec.describe 'hyrax/base/show.json.jbuilder' do
  let(:curation_concern) do
    stub_model(GenericWork, title: ['Test title'])
  end

  before do
    allow(curation_concern).to receive(:etag).and_return('W/"87f79d2244ded4239ad1f0e822c8429b1e72b66c"')
    assign(:curation_concern, curation_concern)
    render
  end

  it "renders json of the curation_concern" do
    json = JSON.parse(rendered)
    expect(json['id']).to eq curation_concern.id.to_s
    expect(json['title']).to match_array curation_concern.title
    expected_fields = curation_concern.class.fields.reject { |f| [:has_model, :create_date].include? f }
    expected_fields << :date_created
    expected_fields.each do |field_symbol|
      expect(json).to have_key(field_symbol.to_s)
    end
    expect(json['version']).to eq 'W/"87f79d2244ded4239ad1f0e822c8429b1e72b66c"'
  end
end

RSpec.describe 'hyrax/base/show.json.jbuilder', :active_fedora, type: :view do
  let(:collection) { valkyrie_create(:hyrax_collection) }
  let(:work) { valkyrie_create(:hyrax_work, title: ['Test title'], member_of_collection_ids: [collection.id]) }

  before do
    allow(view).to receive(:attributes_hidden_from_viewer).and_return([])
    assign(:curation_concern, work)
  end

  it "renders a Hyrax::Resource without converting it" do
    expect(Wings::ActiveFedoraConverter).not_to receive(:convert)
    render
    expect(JSON.parse(rendered)['id']).to eq work.id.to_s
  end

  it "leaves collection membership in place" do
    render
    reloaded = Hyrax.query_service.find_by(id: work.id)
    expect(reloaded.member_of_collection_ids).to eq [collection.id]
  end
end
