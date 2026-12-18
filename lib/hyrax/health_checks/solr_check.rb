# frozen_string_literal: true

module Hyrax
  module HealthChecks
    class SolrCheck < OkComputer::Check
      # @param timeout [Integer, nil] seconds before the ping fails; `nil` waits as long as the service's connection
      def initialize(service: Hyrax::SolrService, timeout: nil)
        @service = service
        @timeout = timeout
      end

      def check
        return if @timeout ? @service.ping(timeout: @timeout) : @service.ping

        mark_message 'Solr connection failed'
        mark_failure
      rescue RSolr::Error::ConnectionRefused => err
        mark_message "Solr connection refused: #{err.message}"
        mark_failure
      rescue RuntimeError => err
        mark_message "Solr connection failed: #{err.message}"
        mark_failure
      end
    end
  end
end
