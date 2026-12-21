# frozen_string_literal: true
module Hyrax
  module Workflow
    ##
    # This is a built in function for workflow, so that a workflow action can be created that
    # removes the creators the ability to alter it.
    #
    # A depositor who manages the work's admin set keeps edit access, since a
    # manager's edit access is granted through the same edit users.
    module RevokeEditFromDepositor
      def self.call(target:, **)
        return true unless target.try(:depositor)

        model = target.try(:model) || target # get the model if target is a ChangeSet
        return true if manages_admin_set?(model, target.depositor)

        model.edit_users = model.edit_users.to_a - Array.wrap(target.depositor)
        model.try(:permission_manager)&.acl&.save

        # If there are a lot of members, revoking access from each could take a
        # long time. Do this work in the background.
        RevokeEditFromMembersJob.perform_later(model, target.depositor)
      end

      def self.manages_admin_set?(model, user_key)
        template = Hyrax::PermissionTemplate.find_by(source_id: model.try(:admin_set_id).to_s)
        template.present? && template.agent_ids_for(agent_type: 'user', access: 'manage').include?(user_key)
      end
      private_class_method :manages_admin_set?
    end
  end
end
