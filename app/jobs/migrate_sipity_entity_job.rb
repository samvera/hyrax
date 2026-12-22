# frozen_string_literal: true

# migrates a resource's sipity entity so it can be found
class MigrateSipityEntityJob < ApplicationJob
  # input [String] id of a migrated resource
  def perform(id:)
    resource = Hyrax.query_service.find_by(id: id)
    Sipity::Entity.for_global_id(Hyrax::GlobalID(resource), resource: resource)
  end
end
