# frozen_string_literal: true
RSpec.describe Hyrax::Statistics::Collections::OverTime do
  subject(:service) do
    described_class.new(delta_x: 1, x_min: Time.zone.yesterday.beginning_of_day, x_max: Time.zone.tomorrow.end_of_day)
  end

  describe "#points", :clean_repo do
    before { FactoryBot.valkyrie_create(:hyrax_collection) }

    it "has the running total of collections at the start of each day" do
      expect(service.points.map(&:last)).to eq [0, 0, 1]
    end
  end
end
