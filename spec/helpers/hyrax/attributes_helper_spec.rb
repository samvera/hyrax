# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Hyrax::AttributesHelper, type: :helper do
  describe '#view_options_for a flexible work' do
    let(:document) { SolrDocument.new('id' => 'w1', 'schema_version_ssi' => '1') }
    let(:presenter) { double('WorkShowPresenter', model: double('Model', model_name: GenericWork.model_name), flexible?: true, solr_document: document) }
    let(:definitions) do
      { abstract: { 'html_dl' => true, 'collection_page' => false, 'display_label' => {}, 'admin_only' => false, 'editor_only' => false },
        keyword: { 'collection_page' => false, 'display_label' => {}, 'admin_only' => false, 'editor_only' => false },
        subject: { 'collection_page' => true, 'display_label' => {}, 'admin_only' => false, 'editor_only' => false } }
        .transform_values(&:with_indifferent_access)
    end

    before { allow(Hyrax::Schema).to receive(:m3_schema_loader).and_return(instance_double(Hyrax::M3SchemaLoader, view_definitions_for: definitions)) }

    it 'leaves out properties whose only view option is for collection pages' do
      expect(helper.view_options_for(presenter).keys).to eq [:abstract]
    end

    context 'when a property sets only collection_page: false and search_results: true' do
      before { definitions[:keyword][:search_results] = true }

      context 'with the separate_profile_views feature off' do
        before { allow(Flipflop).to receive(:separate_profile_views?).and_return(false) }

        it 'shows the property, because search_results counts toward the work page' do
          expect(helper.view_options_for(presenter).keys).to eq %i[abstract keyword]
        end
      end

      context 'with the separate_profile_views feature on' do
        before { allow(Flipflop).to receive(:separate_profile_views?).and_return(true) }

        it 'leaves the property out, because neither option counts toward the work page' do
          expect(helper.view_options_for(presenter).keys).to eq [:abstract]
        end
      end
    end
  end

  describe '#conform_field' do
    it 'returns the field name when no render_term is set' do
      expect(helper.conform_field(:title, {})).to eq(:title)
    end

    it 'returns the render_term when set' do
      expect(helper.conform_field(:based_near, 'render_term' => :based_near_label)).to eq(:based_near_label)
    end

    it 'handles nil options' do
      expect(helper.conform_field(:title, nil)).to eq(:title)
    end
  end

  describe '#conform_options' do
    around do |example|
      original = I18n.locale
      example.run
      I18n.locale = original
    end

    it 'resolves :display_label to a :label using the current locale' do
      view_options = { display_label: { 'en' => 'Title', 'es' => 'Título' } }.with_indifferent_access
      I18n.locale = :es
      result = helper.conform_options(:title, view_options)
      expect(result[:label]).to eq('Título')
    end

    it 'falls back to :default when the current locale is missing' do
      view_options = { display_label: { 'default' => 'Title' } }.with_indifferent_access
      I18n.locale = :fr
      result = helper.conform_options(:title, view_options)
      expect(result[:label]).to eq('Title')
    end

    it 'derives a label from the field name when display_label is empty' do
      result = helper.conform_options(:date_created, {}.with_indifferent_access)
      expect(result[:label]).to eq('Date created')
    end
  end

  describe '#label_facet_registered?' do
    let(:config) { Blacklight::Configuration.new }

    before do
      allow(helper).to receive(:blacklight_config).and_return(config)
    end

    it 'is true when the catalog registered the label facet' do
      config.add_facet_field('subject_label_sim', label: 'Subject')

      expect(helper.label_facet_registered?(:subject)).to be true
    end

    it 'is false when only the id facet is registered' do
      config.add_facet_field('subject_sim', label: 'Subject')

      expect(helper.label_facet_registered?(:subject)).to be false
    end

    it 'is false when the helper has no blacklight config' do
      allow(helper).to receive(:respond_to?).and_call_original
      allow(helper).to receive(:respond_to?).with(:blacklight_config).and_return(false)

      expect(helper.label_facet_registered?(:subject)).to be false
    end
  end

  describe '#schema' do
    it 'returns nil for a nil model' do
      expect(helper.schema(nil)).to be_nil
    end

    it 'returns nil for a model without a schema method' do
      expect(helper.schema(Object.new)).to be_nil
    end

    it 'returns the schema when the model responds to :schema' do
      model = double('Model', schema: :a_schema)
      expect(helper.schema(model)).to eq(:a_schema)
    end
  end

  describe '#field_visible?' do
    let(:admin_ability) { instance_double(Ability, admin?: true) }
    let(:non_admin_ability) { instance_double(Ability, admin?: false) }
    let(:editor_presenter) { double('Presenter', editor?: true) }
    let(:non_editor_presenter) { double('Presenter', editor?: false) }

    context 'when no visibility flags are set' do
      it 'is true regardless of user' do
        allow(helper).to receive(:current_ability).and_return(Ability.new(nil))
        expect(helper.field_visible?({}, non_editor_presenter)).to be true
      end
    end

    context 'when show_page is false' do
      let(:view_options) { { show_page: false } }

      it 'is false for admins' do
        allow(helper).to receive(:current_ability).and_return(admin_ability)
        expect(helper.field_visible?(view_options, editor_presenter)).to be false
      end

      it 'is false for non-admins' do
        allow(helper).to receive(:current_ability).and_return(non_admin_ability)
        expect(helper.field_visible?(view_options, non_editor_presenter)).to be false
      end

      it 'is false for an anonymous visitor' do
        allow(helper).to receive(:current_ability).and_return(Ability.new(nil))
        expect(helper.field_visible?(view_options, non_editor_presenter)).to be false
      end
    end

    context 'when show_page is true' do
      it 'is true (does not suppress the field)' do
        allow(helper).to receive(:current_ability).and_return(non_admin_ability)
        expect(helper.field_visible?({ show_page: true }, non_editor_presenter)).to be true
      end
    end

    context 'when position is featured' do
      let(:view_options) { { position: 'featured' } }

      it 'is false so the field is not duplicated in the attribute list' do
        allow(helper).to receive(:current_ability).and_return(non_admin_ability)
        expect(helper.field_visible?(view_options, non_editor_presenter)).to be false
      end

      it 'is false even for admins' do
        allow(helper).to receive(:current_ability).and_return(admin_ability)
        expect(helper.field_visible?(view_options, editor_presenter)).to be false
      end

      it 'accepts a symbol value' do
        allow(helper).to receive(:current_ability).and_return(non_admin_ability)
        expect(helper.field_visible?({ position: :featured }, non_editor_presenter)).to be false
      end
    end

    context 'when position is set to a non-featured value' do
      it 'does not suppress the field' do
        allow(helper).to receive(:current_ability).and_return(non_admin_ability)
        expect(helper.field_visible?({ position: 'sidebar' }, non_editor_presenter)).to be true
      end
    end

    context 'when admin_only is set' do
      let(:view_options) { { admin_only: true } }

      it 'is true for admins' do
        allow(helper).to receive(:current_ability).and_return(admin_ability)
        expect(helper.field_visible?(view_options, non_editor_presenter)).to be true
      end

      it 'is false for non-admins' do
        allow(helper).to receive(:current_ability).and_return(non_admin_ability)
        expect(helper.field_visible?(view_options, non_editor_presenter)).to be false
      end

      it 'is false for an anonymous visitor' do
        allow(helper).to receive(:current_ability).and_return(Ability.new(nil))
        expect(helper.field_visible?(view_options, non_editor_presenter)).to be false
      end

      it 'is false for a single-use link viewer, whose ability has no admin?' do
        allow(helper).to receive(:current_ability).and_return(Hyrax::SingleUseLinksViewerController::Ability.new(nil, nil))
        expect(helper.field_visible?(view_options, non_editor_presenter)).to be false
      end
    end

    context 'when editor_only is set' do
      let(:view_options) { { editor_only: true } }

      before { allow(helper).to receive(:current_ability).and_return(non_admin_ability) }

      it 'is true when the presenter reports the user as an editor' do
        expect(helper.field_visible?(view_options, editor_presenter)).to be true
      end

      it 'is false when the presenter reports the user is not an editor' do
        expect(helper.field_visible?(view_options, non_editor_presenter)).to be false
      end

      it 'is false when the presenter does not respond to editor?' do
        expect(helper.field_visible?(view_options, Object.new)).to be false
      end
    end

    context 'when both admin_only and editor_only are set' do
      let(:view_options) { { admin_only: true, editor_only: true } }

      it 'requires both: passes only when user is admin and presenter reports editor' do
        allow(helper).to receive(:current_ability).and_return(admin_ability)
        expect(helper.field_visible?(view_options, editor_presenter)).to be true
      end

      it 'is false when user is admin but not an editor of the record' do
        allow(helper).to receive(:current_ability).and_return(admin_ability)
        expect(helper.field_visible?(view_options, non_editor_presenter)).to be false
      end

      it 'is false when user is an editor of the record but not an admin' do
        allow(helper).to receive(:current_ability).and_return(non_admin_ability)
        expect(helper.field_visible?(view_options, editor_presenter)).to be false
      end
    end
  end
end
