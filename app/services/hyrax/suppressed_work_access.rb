# frozen_string_literal: true
module Hyrax
  ##
  # Decides who may view a work while it is suppressed in a workflow: anyone
  # permitted to take a workflow action on it in its current state, and its
  # depositor.
  module SuppressedWorkAccess
    ##
    # @param document [SolrDocument]
    # @param user [User]
    # @return [Boolean]
    def self.viewable_by?(document:, user:)
      workflow_actor?(document: document, user: user) || depositor?(document: document, user: user)
    end

    ##
    # @param document [SolrDocument]
    # @param ability [Ability]
    # @return [Boolean] whether the work is suppressed and the ability may read
    #   it but neither edit it nor view it as a suppressed work
    def self.restricted?(document:, ability:)
      return false unless document.suppressed? && ability.can?(:read, document)
      return false if ability.can?(:edit, document)
      !viewable_by?(document: document, user: ability.current_user)
    end

    ##
    # @param document [SolrDocument]
    # @param user [User]
    # @return [Boolean] whether the work is suppressed and the user may take a
    #   workflow action on it in its current state through a role other than
    #   depositing
    def self.reviewer?(document:, user:)
      return false unless document.suppressed?
      entity = Sipity::Entity(document)
      roles = Hyrax::Workflow::PermissionQuery.scope_processing_workflow_roles_for_user_and_entity(user: user, entity: entity)
                                              .joins(:role).where.not(sipity_roles: { name: Hyrax::RoleRegistry::DEPOSITING })
      Sipity::WorkflowStateActionPermission.joins(:workflow_state_action)
                                           .where(workflow_role_id: roles.select(:id),
                                                  sipity_workflow_state_actions: { originating_workflow_state_id: entity.workflow_state_id })
                                           .exists?
    rescue Sipity::ConversionError
      false
    end

    def self.depositor?(document:, user:)
      depositor = document[DepositSearchBuilder.depositor_field]&.first
      depositor.present? && depositor == user&.user_key
    end
    private_class_method :depositor?

    def self.workflow_actor?(document:, user:)
      Hyrax::Workflow::PermissionQuery.scope_permitted_workflow_actions_available_for_current_state(user: user, entity: document).any?
    rescue Sipity::ConversionError
      # The work doesn't have a sipity workflow entity
      false
    end
    private_class_method :workflow_actor?
  end
end
