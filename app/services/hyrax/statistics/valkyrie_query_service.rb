# frozen_string_literal: true
module Hyrax
  module Statistics
    class ValkyrieQueryService < QueryService
      # query to find works created during the time range
      # @param [DateTime] start_datetime starting date time for range query
      # @param [DateTime] end_datetime ending date time for range query
      def find_by_date_created(start_datetime, end_datetime = nil)
        return [] if start_datetime.blank? # no date just return nothing
        return super unless non_wings_valkyire?

        Hyrax.query_service.custom_queries.find_by_date_range(start_datetime: start_datetime,
                                                              end_datetime: end_datetime,
                                                              models: relation.allowable_types).to_a
      end

      def find_registered_in_date_range(start_datetime, end_datetime = nil)
        return super unless non_wings_valkyire?
        find_by_date_created(start_datetime, end_datetime) & where_registered.to_a
      end

      def find_public_in_date_range(start_datetime, end_datetime = nil)
        return super unless non_wings_valkyire?
        find_by_date_created(start_datetime, end_datetime) & where_public.to_a
      end

      # @param [DateTime] start_datetime counts works created at any time when blank
      # @param [DateTime] end_datetime
      # @param [String] access_level counts only works readable by this group, e.g. 'public'
      # @return [Integer]
      def count_works(start_datetime: nil, end_datetime: nil, access_level: nil)
        return count_works_in_relation(start_datetime, end_datetime, access_level) unless non_wings_valkyire?

        models = relation.allowable_types.map { |model| "\"#{model}\"" }.join(' OR ')
        clauses = ["has_model_ssim:(#{models})"]
        clauses << build_date_query(start_datetime, end_datetime) if start_datetime.present?
        clauses << "#{Hydra.config.permissions.read.group}:#{access_level}" if access_level
        Hyrax::SolrService.count(clauses.join(' AND '))
      end

      def relation
        return super unless non_wings_valkyire?
        Hyrax::ValkyrieWorkRelation.new
      end

      private

      def count_works_in_relation(start_datetime, end_datetime, access_level)
        works = start_datetime.blank? ? relation : find_by_date_created(start_datetime, end_datetime)
        works = works.merge(where_access_is(access_level)) if access_level
        works.count
      end

      def where_access_is(access_level)
        # returns all works where the access level is public
        return super unless non_wings_valkyire?

        Hyrax.custom_queries.find_models_by_access(mode: 'read',
                                                   models: relation.allowable_types,
                                                   group: true,
                                                   agent: access_level)
      end

      def non_wings_valkyire?
        Hyrax.config.use_valkyrie? && (!defined?(Wings) || (defined?(Wings) && Hyrax.config.disable_wings))
      end
    end
  end
end
