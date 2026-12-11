# frozen_string_literal: true
if Rails.version < '7'
  module Blacklight
    class RuntimeRegistry
      class << self
        def stats
          # Thread.current, not ActiveSupport::IsolatedExecutionState, since Blacklight supports Rails < 7.0.
          Thread.current[:blacklight_solr_runtime] ||= Stats.new
        end
      end
    end
  end
end
