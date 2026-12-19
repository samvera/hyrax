# frozen_string_literal: true
module Hyrax
  # Overrides FilterSuppressed filter to hide documents marked as
  # suppressed when the current user is neither the depositor nor permitted
  # to take workflow actions for the work's current state
  #
  # Assumes presence of `blacklight_params[:id]` and a SolrDocument
  # corresponding to that `:id` value
  module FilterSuppressedWithRoles
    extend ActiveSupport::Concern
    include FilterSuppressed

    # @note This is another case in which the Sipity workflows and the
    #       SOLR permissions are not adequately synchronized.  Sipity COULD
    #       be used to include that information, however that is not
    #       presently scoped work.
    #
    # @see SuppressedWorkAccess
    def only_active_works(solr_parameters)
      current_work = ::SolrDocument.find(blacklight_params[:id])
      return if SuppressedWorkAccess.viewable_by?(document: current_work, user: current_ability.current_user)
      super
    end
  end
end
