# frozen_string_literal: true
RSpec.describe Hyrax::CustomQueries::FindModelsByAccess, :clean_repo do
  subject(:query_handler) { described_class.new(query_service: Hyrax.query_service) }

  before do
    docs = Array.new(12) { |i| { id: "public-#{i}", has_model_ssim: ['Monograph'], read_access_group_ssim: ['public'] } }
    docs << { id: "registered", has_model_ssim: ['Monograph'], read_access_group_ssim: ['registered'] }
    docs << { id: "other-model", has_model_ssim: ['Collection'], read_access_group_ssim: ['public'] }
    Hyrax::SolrService.add(docs)
    allow(Hyrax.query_service).to receive(:find_many_by_ids) { |ids:| ids }
  end

  after { Hyrax::SolrService.wipe! }

  it "finds every match, past Solr's default of 10 rows" do
    found = query_handler.find_models_by_access(mode: 'read', models: ['Monograph'], group: true, agent: 'public')
    expect(found).to match_array(Array.new(12) { |i| "public-#{i}" })
  end
end
