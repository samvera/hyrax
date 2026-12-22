# frozen_string_literal: true
module Hyrax
  module Statistics
    module Collections
      class OverTime < Statistics::SolrOverTime
        private

        def models
          Hyrax::ModelRegistry.collection_rdf_representations
        end
      end
    end
  end
end
