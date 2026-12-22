# frozen_string_literal: true
hidden = @curation_concern.is_a?(Hyrax::Resource) ? attributes_hidden_from_viewer(@curation_concern) : []

if @curation_concern.is_a?(Hyrax::Resource) && Object.const_defined?("Wings")
  # Load the saved object read-only; #convert assigns every attribute back onto it, which writes to Fedora.
  converter = ::Wings::ActiveFedoraConverter.new(resource: @curation_concern)
  @curation_concern = begin
                        converter.active_fedora_class.find(converter.id)
                      rescue ::ActiveFedora::ObjectNotFoundError
                        converter.convert
                      end
end

json.extract! @curation_concern, *@curation_concern.class.fields.reject { |f| [:has_model, *hidden].include? f }
json.id @curation_concern.id.to_s
json.version @curation_concern.try(:etag)
