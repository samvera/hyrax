# frozen_string_literal: true
module Hyrax
  module Statistics
    module Works
      class OverTime < Statistics::SolrOverTime
        def points
          super[0...-1]
        end

        private

        def models
          Hyrax::ModelRegistry.work_rdf_representations
        end
      end
    end
  end
end
