# frozen_string_literal: true

require 'hyrax/health_checks/solr_check'

RSpec.describe Hyrax::HealthChecks::SolrCheck do
  subject(:check) { described_class.new }

  it 'connects to solr' do
    expect { check.check }
      .not_to change { check.failure_occurred }
  end

  context 'with a broken solr service' do
    subject(:check) { described_class.new(service: solr_service) }
    let(:solr_service) { double(Hyrax::SolrService) }

    before { allow(solr_service).to receive(:ping).and_raise('oh no!') }

    it 'marks a failure' do
      expect { check.check }
        .to change { check.failure_occurred }
        .to true
    end
  end

  context 'with a timeout' do
    subject(:check) { described_class.new(service: solr_service, timeout: 1) }
    let(:solr_service) { Hyrax::SolrService.new }
    # Accepts connections into the backlog but never replies, like a hung Solr.
    let!(:server) { TCPServer.new('127.0.0.1', 0) }

    before do
      allow(solr_service).to receive(:connection)
        .and_return(RSolr.connect(url: "http://127.0.0.1:#{server.addr[1]}/solr/hyrax/"))
    end

    after { server.close }

    it 'fails within the timeout when Solr hangs' do
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      check.check

      expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 2
      expect(check.failure_occurred).to be true
    end
  end
end
