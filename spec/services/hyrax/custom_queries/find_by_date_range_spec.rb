# frozen_string_literal: true
RSpec.describe Hyrax::CustomQueries::FindByDateRange, :clean_repo do
  subject(:query_handler) { described_class.new(query_service: Hyrax.query_service) }

  def solr_doc(id, created, model: 'Monograph')
    { id: id, has_model_ssim: [model], system_create_dtsi: created }
  end

  before do
    docs = Array.new(12) { |i| solr_doc("in-range-#{i}", "2026-03-01T12:00:00Z") }
    docs << solr_doc("too-early", "2026-02-28T12:00:00Z")
    docs << solr_doc("later", "2026-03-03T12:00:00Z")
    docs << solr_doc("other-model", "2026-03-01T12:00:00Z", model: 'Collection')
    Hyrax::SolrService.add(docs)
    allow(Hyrax.query_service).to receive(:find_many_by_ids) { |ids:| ids }
  end

  after { Hyrax::SolrService.wipe! }

  let(:in_range) { Array.new(12) { |i| "in-range-#{i}" } }

  it "finds every match, past Solr's default of 10 rows" do
    found = query_handler.find_by_date_range(start_datetime: Time.utc(2026, 3, 1), end_datetime: Time.utc(2026, 3, 2), models: ['Monograph'])
    expect(found).to match_array(in_range)
  end

  it "has no upper limit without an end date" do
    found = query_handler.find_by_date_range(start_datetime: Time.utc(2026, 3, 1), models: ['Monograph'])
    expect(found).to match_array(in_range + ['later'])
  end
end
