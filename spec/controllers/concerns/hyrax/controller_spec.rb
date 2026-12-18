# frozen_string_literal: true
RSpec.describe Hyrax::Controller, type: :controller do
  controller(ApplicationController) do
    def index
      render plain: 'ok'
    end
  end

  describe '#default_url_options' do
    around do |example|
      original_locale = I18n.locale
      example.run
      I18n.locale = original_locale
    end

    context 'when the current locale is the default' do
      it 'omits :locale so URLs are not polluted with ?locale=' do
        I18n.locale = I18n.default_locale
        expect(controller.default_url_options).not_to have_key(:locale)
      end
    end

    context 'when the current locale differs from the default' do
      it 'includes :locale to preserve user locale across requests' do
        non_default = (I18n.available_locales - [I18n.default_locale]).first
        skip 'no non-default locale available' if non_default.nil?

        I18n.locale = non_default
        expect(controller.default_url_options[:locale]).to eq(non_default)
      end

      it 'does not leak the locale into later default-locale requests' do
        non_default = (I18n.available_locales - [I18n.default_locale]).first
        skip 'no non-default locale available' if non_default.nil?

        I18n.locale = non_default
        controller.default_url_options
        I18n.locale = I18n.default_locale

        expect(controller.class.default_url_options).not_to have_key(:locale)
        expect(controller.default_url_options).not_to have_key(:locale)
      end
    end
  end

  describe "#render_bookmarks_control?" do
    context "when bookmarks are off" do
      before { allow(Flipflop).to receive(:bookmarks?).and_return(false) }

      it "is false" do
        expect(controller.view_context.render_bookmarks_control?).to be false
      end
    end

    context "when bookmarks are on" do
      before { allow(Flipflop).to receive(:bookmarks?).and_return(true) }

      it "defers to Blacklight" do
        sign_in FactoryBot.create(:user)
        expect(controller.view_context.render_bookmarks_control?).to be true
      end
    end
  end
end
