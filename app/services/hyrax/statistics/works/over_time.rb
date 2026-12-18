# frozen_string_literal: true
module Hyrax
  module Statistics
    module Works
      class OverTime < Statistics::SolrOverTime
        private

        def models
          Hyrax::ModelRegistry.work_rdf_representations
        end
      end
    end
  end
end
