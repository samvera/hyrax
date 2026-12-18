# frozen_string_literal: true
module Hyrax
  module Statistics
    # An abstract class for cumulative graphs of indexed objects, counted with one Solr request.
    # You must provide a `models` method in the concrete class
    class SolrOverTime < OverTime
      # @return [Array<Array>] a point for x_min and each step after it, ending with the first past x_max
      def points
        return [] if @x_min > @x_max

        dates = [@x_min]
        dates << dates.last + @delta_x.days while dates.last <= @x_max

        total = 0
        totals = new_counts(dates.last).map { |count| total += count }
        dates.zip([0, *totals]).map { |date, count| [@x_output.call(date), count] }
      end

      private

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
