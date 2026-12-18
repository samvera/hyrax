# frozen_string_literal: true
module Hyrax
  module Statistics
    # An abstract class for cumulative graphs of indexed objects, counted with one Solr request.
    # You must provide a `models` method in the concrete class
    class SolrOverTime < OverTime
      # @return [Array<Array>] for x_min and every delta_x days up to x_max, the number created before it
      def points
        dates = point_dates
        return [] if dates.empty?

        total = 0
        totals = [0, *new_counts(dates.last).map { |count| total += count }]
        dates.zip(totals).map { |date, count| [@x_output.call(date), count] }
      end

      private

      def point_dates
        dates = []
        date = @x_min
        while date <= @x_max
          dates << date
          date += @delta_x.days
        end
        dates
      end

      def new_counts(end_date)
        query = Hyrax::SolrQueryService.new.with_field_pairs(field_pairs: { has_model_ssim: models.join(',') }, type: 'terms').build
        Hyrax::SolrService.count_by_date(query, from: @x_min, to: end_date, every: @delta_x.days).values
      end

      # @return [Array<String>] has_model_ssim values
      def models
        raise NotImplementedError, "Implement the models method in a concrete class"
      end
    end
  end
end
