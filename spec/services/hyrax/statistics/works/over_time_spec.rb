# frozen_string_literal: true
RSpec.describe Hyrax::Statistics::Works::OverTime, :clean_repo do
  subject(:service) do
    described_class.new(delta_x: 1, x_min: Time.utc(2026, 3, 1), x_max: Time.utc(2026, 3, 3).end_of_day, x_output: ->(x) { x.strftime('%F') })
  end

  def solr_doc(id, created, model: 'Monograph')
    { id: id, has_model_ssim: [model], system_create_dtsi: created }
  end

  before do
    allow(Hyrax::ModelRegistry).to receive(:work_rdf_representations).and_return(['Monograph', 'GenericWork'])
    docs = Array.new(12) { |i| solr_doc("day-one-#{i}", '2026-03-01T12:00:00Z') }
    docs << solr_doc('day-two', '2026-03-02T12:00:00Z', model: 'GenericWork')
    docs << solr_doc('too-early', '2026-02-28T12:00:00Z')
    docs << solr_doc('collection', '2026-03-01T12:00:00Z', model: 'Collection')
    Hyrax::SolrService.add(docs)
  end

  after { Hyrax::SolrService.wipe! }

  it "has the running total of works at the start of each day" do
    expect(service.points.to_a).to eq [['2026-03-01', 0], ['2026-03-02', 12], ['2026-03-03', 13]]
  end

  it "makes one Solr request" do
    expect(Hyrax::SolrService).to receive(:count_by_date).once.and_call_original
    service.points.to_a
  end

  it "has no points when the dates are reversed" do
    expect(described_class.new(x_min: Time.utc(2026, 3, 2), x_max: Time.utc(2026, 3, 1)).points.to_a).to be_empty
  end
end
