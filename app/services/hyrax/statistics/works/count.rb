# frozen_string_literal: true
module Hyrax
  module Statistics
    module Works
      class Count
        attr_reader :start_date, :end_date

        # @api public
        # Retrieves the count of works in the system filtered by the start_date and end_date if present
        #
        # @param [Time] start_date Filters the statistics returned by the class to after this date. nil means no filter
        # @param [Time] end_date Filters the statistics returned by the class to before this date. nil means today
        # @return [Hash] A hash with the total files by permission for the system
        # @see #by_permission
        def self.by_permission(start_date: nil, end_date: nil)
          new(start_date, end_date).by_permission
        end

        # @param [Time] start_date Filters the statistics returned by the class to after this date. nil means no filter
        # @param [Time] end_date Filters the statistics returned by the class to before this date. nil means today
        def initialize(start_date = nil, end_date = nil)
          @start_date = start_date
          @end_date = end_date
        end

        # Retrieves the count of works in the system filtered by the start_date and end_date if present
        #
        # @return [Hash] A hash with the total files by permission for the system
        # @option [Number] :total Total number of files without regard to permissions
        # @option [Number] :public Total number of files that have public permissions
        # @option [Number] :registered Total number of files that have registered (logged in) permissions
        # @option [Number] :private Total number of files that have private permissions
        def by_permission
          total, public_count, registered_count = count_works
          { total: total,
            public: public_count,
            registered: registered_count,
            private: total - (registered_count + public_count) }
        end

        private

        # @return [Array<Integer>] the number of works, and how many are public and registered
        def count_works
          readable_by = ['public', 'registered'].map { |group| "#{Hydra.config.permissions.read.group}:#{group}" }
          result = Hyrax::SolrService.query_result(works_query, rows: 0, facet: true, 'facet.query': readable_by)
          [result['response']['numFound'], *result['facet_counts']['facet_queries'].values_at(*readable_by)]
        end

        def works_query
          models = Hyrax::ModelRegistry.work_rdf_representations.join(',')
          query = Hyrax::SolrQueryService.new.with_field_pairs(field_pairs: { has_model_ssim: models }, type: 'terms').build
          query += " AND #{query_service.build_date_query(start_date, end_date)}" if start_date.present?
          query
        end

        def query_service
          @query_service ||= Hyrax::Statistics::ValkyrieQueryService.new
        end
      end
    end
  end
end
