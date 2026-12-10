# frozen_string_literal: true
module Hyrax
  class PermissionsController < ApplicationController
    resource_klass = Hyrax.config.use_valkyrie? ? Hyrax::Resource : ActiveFedora::Base
    load_resource class: resource_klass, instance_name: :curation_concern

    attr_reader :curation_concern
    helper_method :curation_concern

    def confirm
      # intentional noop to display default view
    end
    Hyrax.deprecator.deprecate_methods(self, confirm: "Use the #confirm_access action instead.")

    def copy
      authorize! :edit, curation_concern
      VisibilityCopyJob.perform_later(curation_concern)
      flash_message = 'Updating file permissions. This may take a few minutes. You may want to refresh your browser or return to this record later to see the updated file permissions.'
      redirect_to [main_app, curation_concern], notice: flash_message
    end

    def confirm_access
      # intentional noop to display default view
    end

    def copy_access
      authorize! :edit, curation_concern
      # copy visibility
      VisibilityCopyJob.perform_later(curation_concern)

      # Copy permissions for AF work
      # Due to performance issues for a Hyrax::Resource in Fedora 6, permissions are copied
      # during visibility copy instead of reloading and iterating again.
      InheritPermissionsJob.perform_later(curation_concern) unless curation_concern.is_a?(Hyrax::Resource)
      redirect_to [main_app, curation_concern], notice: I18n.t("hyrax.upload.change_access_flash_message")
    end
  end
end
