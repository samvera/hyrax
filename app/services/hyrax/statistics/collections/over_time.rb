# frozen_string_literal: true
module Hyrax
  module Statistics
    module Collections
      class OverTime < Statistics::SolrOverTime
        def points
          super.drop(1)
        end

        private

        def models
          Hyrax::ModelRegistry.collection_rdf_representations
        end
      end
    end
  end
end
