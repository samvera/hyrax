# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Hyrax::M3SchemaLoader do
  subject(:schema_loader) { described_class.new }
  let(:profile) { YAML.safe_load_file(Hyrax::Engine.root.join('spec', 'fixtures', 'files', 'm3_profile.yaml')) }
  let(:schema) do
    Hyrax::FlexibleSchema.create(
      profile: profile
    )
  end

  before do
    allow(Hyrax.config).to receive(:flexible?).and_return(true)
    allow(Hyrax::FlexibleSchema).to receive(:find_by).and_return(schema)
  end

  describe '#attributes_for' do
    it 'provides an attributes hash' do
      expect(schema_loader.attributes_for(schema: Monograph.to_s))
        .to include(title: Valkyrie::Types::Array.of(Valkyrie::Types::String),
                    depositor: Valkyrie::Types::String)
    end

    it 'provides access to attribute metadata' do
      expect(schema_loader.attributes_for(schema: Monograph.to_s)[:title].meta)
        .to include({ "type" => "string",
                      "form" => { "multiple" => true, "primary" => true, "required" => true },
                      "index_keys" => ["title_sim", "title_tesim"],
                      "multiple" => true,
                      "predicate" => "http://purl.org/dc/terms/title" })
    end

    context 'with generated resource' do
      let(:sample_attribute) do
        YAML.safe_load(<<-YAML)
          properties:
            sample_attribute:
              available_on:
                class:
                - Monograph
              cardinality:
                minimum: 0
                maximum: 1
              multi_value: false
              controlled_values:
                format: http://www.w3.org/2001/XMLSchema#string
                sources:
                - 'null'
              display_label:
                default: Sample Attribute
              property_uri: http://hyrax-example.com/sample_attribute
              range: http://www.w3.org/2001/XMLSchema#string
              sample_values:
              - Example Sample Attribute
        YAML
      end
      let(:schema) do
        Hyrax::FlexibleSchema.create(
          profile: profile.deep_merge(sample_attribute)
        )
      end

      it 'provides an attributes hash' do
        expect(schema_loader.attributes_for(schema: Monograph.to_s))
          .to include(sample_attribute: Valkyrie::Types::Array.of(Valkyrie::Types::String))
      end
    end

    it 'provides a default schema for an undefined schema' do
      expect(schema_loader.attributes_for(schema: :NOT_A_SCHEMA))
        .to include(title: Valkyrie::Types::Array.of(Valkyrie::Types::String))
    end
  end

  describe '#index_rules_for' do
    it 'provides index configuration' do
      expect(schema_loader.index_rules_for(schema: Monograph.to_s)).to include(title_sim: :title, title_tesim: :title)
    end
  end

  describe '#authority_rules_for' do
    let(:controlled_properties) do
      YAML.safe_load(<<-YAML)
        properties:
          resource_type:
            available_on:
              class:
                - GenericWork
                - Monograph
            controlled_values:
              format: http://www.w3.org/2001/XMLSchema#string
              sources:
                - resource_types
            display_label:
              default: Resource Type
            indexing:
              - resource_type_sim
              - resource_type_tesim
            property_uri: http://purl.org/dc/terms/type
            range: http://www.w3.org/2001/XMLSchema#string
          monograph_resource_type:
            name: resource_type
            available_on:
              class:
                - Monograph
            controlled_values:
              format: http://www.w3.org/2001/XMLSchema#string
              sources:
                - monograph_types
            display_label:
              default: Resource Type
            indexing:
              - resource_type_sim
              - resource_type_tesim
            property_uri: http://purl.org/dc/terms/type
            range: http://www.w3.org/2001/XMLSchema#string
          free_text_note:
            available_on:
              class:
                - GenericWork
                - Monograph
            controlled_values:
              format: http://www.w3.org/2001/XMLSchema#string
              sources:
                - "null"
            display_label:
              default: Free Text Note
            indexing:
              - free_text_note_tesim
            property_uri: http://example.org/free_text_note
            range: http://www.w3.org/2001/XMLSchema#string
      YAML
    end

    let(:profile) do
      base = YAML.safe_load_file(Hyrax::Engine.root.join('spec', 'fixtures', 'files', 'm3_profile.yaml'))
      base['properties'] = base['properties'].merge(controlled_properties['properties'])
      base
    end

    it 'maps a controlled attribute to its authority name' do
      expect(schema_loader.authority_rules_for(schema: 'GenericWork'))
        .to include(resource_type: 'resource_types')
    end

    it 'omits free-text properties whose only source is the null sentinel' do
      expect(schema_loader.authority_rules_for(schema: 'GenericWork'))
        .not_to have_key(:free_text_note)
    end

    it 'answers the authority the class-specific entry declares, not the shared one' do
      expect(schema_loader.authority_rules_for(schema: Monograph.to_s))
        .to include(resource_type: 'monograph_types')
      expect(schema_loader.authority_rules_for(schema: 'GenericWork'))
        .to include(resource_type: 'resource_types')
    end

    it 'keys a name: surrogate under the attribute it stands in for' do
      rules = schema_loader.authority_rules_for(schema: Monograph.to_s)

      expect(rules).to have_key(:resource_type)
      expect(rules).not_to have_key(:monograph_resource_type)
    end
  end

  describe '#form_definitions_for' do
    it 'provides form configuration' do
      expect(schema_loader.form_definitions_for(schema: Monograph.to_s))
        .to eq(title: { required: true, primary: true, multiple: true })
    end

    context 'with context filtering' do
      let(:profile_with_context_form) do
        modified_profile = profile.dup
        modified_profile['properties']['dimensions'] = {
          'available_on' => {
            'class' => ['Monograph'],
            'context' => ['primary_context']
          },
          'cardinality' => { 'minimum' => 0 },
          'data_type' => 'array',
          'display_label' => { 'default' => 'Dimensions' },
          'form' => { 'primary' => false, 'multiple' => true },
          'property_uri' => 'http://purl.org/dc/terms/format',
          'range' => 'http://www.w3.org/2001/XMLSchema#string'
        }
        modified_profile
      end
      let(:schema_with_context_form) do
        Hyrax::FlexibleSchema.create(
          profile: profile_with_context_form
        )
      end

      before do
        allow(Hyrax::FlexibleSchema).to receive(:find_by).and_return(schema_with_context_form)
      end

      it 'excludes context-specific fields when no context is provided' do
        result = schema_loader.form_definitions_for(schema: Monograph.to_s, contexts: nil)
        expect(result).to eq(title: { required: true, primary: true, multiple: true })
        expect(result).not_to have_key(:dimensions)
      end

      it 'includes context-specific fields when matching context is provided' do
        result = schema_loader.form_definitions_for(schema: Monograph.to_s, contexts: ['primary_context'])
        expect(result).to include(:title, :dimensions)
        expect(result[:dimensions]).to eq(primary: false, multiple: true, required: false)
      end

      it 'excludes context-specific fields when non-matching context is provided' do
        result = schema_loader.form_definitions_for(schema: Monograph.to_s, contexts: ['other_context'])
        expect(result).not_to have_key(:dimensions)
        expect(result).to include(:title)
      end
    end
  end

  describe '#view_definitions_for' do
    context 'when work type properties have only display_label and admin_only with no additional view options' do
      it 'returns nothing' do
        expect(schema_loader.view_definitions_for(schema: Monograph.to_s)).to eq({})
      end
    end

    context 'when a property declares editor_only via the indexing array' do
      let(:profile_with_editor_only) do
        modified_profile = profile.dup
        modified_profile['properties']['abstract']['available_on']['class'] << 'Monograph'
        modified_profile['properties']['abstract']['indexing'] = ['abstract_tesim', 'stored_searchable', 'editor_only']
        modified_profile
      end
      let(:schema_with_editor_only) do
        Hyrax::FlexibleSchema.create(profile: profile_with_editor_only)
      end

      before { allow(Hyrax::FlexibleSchema).to receive(:find_by).and_return(schema_with_editor_only) }

      it 'includes the field with editor_only true in view options' do
        result = schema_loader.view_definitions_for(schema: Monograph.to_s)
        expect(result[:abstract]).to include("editor_only" => true)
      end
    end

    context 'when work type properties have display_label, admin_only, and additional view options' do
      let(:profile_with_view) do
        modified_profile = profile.dup
        modified_profile['properties']['creator']['view'] = {
          'label' => { 'en' => 'Creator' },
          'html_dl' => true
        }
        modified_profile['properties']['abstract']['available_on']['class'] << 'Monograph'
        modified_profile['properties']['description'] = {
          'available_on' => {
            'class' => ['Monograph']
          },
          'cardinality' => { 'minimum' => 0 },
          'data_type' => 'array',
          'property_uri' => 'http://purl.org/dc/terms/description',
          'range' => 'http://www.w3.org/2001/XMLSchema#string',
          'display_label' => {
            'default' => 'blacklight.search.fields.show.description_tesim'
          },
          'view' => {
            'html_dl' => true
          }
        }
        modified_profile
      end
      let(:schema_with_view) do
        Hyrax::FlexibleSchema.create(
          profile: profile_with_view
        )
      end

      before do
        allow(Hyrax::FlexibleSchema).to receive(:find_by).and_return(schema_with_view)
      end

      it 'returns only properties with additional view options' do
        expect(schema_loader.view_definitions_for(schema: GenericWork.to_s))
          .to eq({
                   creator: { "html_dl" => true, "display_label" => { "default" => "Creator" }, "admin_only" => false, "editor_only" => false },
                   keyword: { "render_as" => "linked", "html_dl" => true, "display_label" => { "default" => "Keyword" }, "admin_only" => false, "editor_only" => false },
                   abstract: { "html_dl" => true, "display_label" => { "default" => "Abstract" }, "admin_only" => false, "editor_only" => false }
                 })
      end

      it 'excludes deprecated view.label from properties' do
        expect(schema_loader.view_definitions_for(schema: Monograph.to_s)[:creator])
          .to eq({
                   "display_label" => { "default" => "Creator" }, "admin_only" => false, "editor_only" => false, "html_dl" => true
                 })
      end
    end

    context 'when a property declares view options for search results' do
      def view_definitions_with(view)
        modified_profile = profile.deep_dup
        modified_profile['properties']['abstract']['view'] = view
        allow(Hyrax::FlexibleSchema).to receive(:find_by).and_return(Hyrax::FlexibleSchema.create(profile: modified_profile))
        schema_loader.view_definitions_for(schema: GenericWork.to_s)
      end

      it 'keeps a property that is only hidden from search results without separate profile views' do
        expect(view_definitions_with('search_results' => false)).to have_key(:abstract)
      end
    end

    context 'when a property declares view options for search results with separate profile views' do
      before { allow(Flipflop).to receive(:separate_profile_views?).and_return(true) }

      def view_definitions_with(view)
        modified_profile = profile.deep_dup
        modified_profile['properties']['abstract']['view'] = view
        allow(Hyrax::FlexibleSchema).to receive(:find_by).and_return(Hyrax::FlexibleSchema.create(profile: modified_profile))
        schema_loader.view_definitions_for(schema: GenericWork.to_s)
      end

      it 'leaves out a property that only opts in to search results' do
        expect(view_definitions_with('search_results' => true)).not_to have_key(:abstract)
      end

      it 'leaves out a property that is only hidden from search results' do
        expect(view_definitions_with('search_results' => false)).not_to have_key(:abstract)
      end

      it 'leaves out a property that only sets its search results truncation' do
        expect(view_definitions_with('search_results_truncate' => 50)).not_to have_key(:abstract)
      end

      it 'keeps a property with show page options that is hidden from search results' do
        expect(view_definitions_with('html_dl' => true, 'search_results' => false)).to have_key(:abstract)
      end
    end

    context 'with context filtering' do
      let(:profile_with_context) do
        modified_profile = profile.dup
        modified_profile['properties']['keyword']['available_on'] = {
          'class' => ['Monograph'],
          'context' => 'flexible_context'
        }
        modified_profile['properties']['abstract']['available_on'] = {
          'class' => ['Monograph']
        }
        modified_profile
      end
      let(:schema_with_context) do
        Hyrax::FlexibleSchema.create(
          profile: profile_with_context
        )
      end

      before do
        allow(Hyrax::FlexibleSchema).to receive(:find_by).and_return(schema_with_context)
      end

      context 'when no context is provided' do
        it 'excludes fields with context requirements' do
          result = schema_loader.view_definitions_for(schema: Monograph.to_s, contexts: nil)
          expect(result)
            .to eq(
              abstract: { "html_dl" => true, "display_label" => { "default" => "Abstract" }, "admin_only" => false, "editor_only" => false }
            )
          expect(result).not_to have_key(:context)
        end
      end

      context 'when a context is provided' do
        it 'includes fields matching the context' do
          expect(schema_loader.view_definitions_for(schema: Monograph.to_s, contexts: 'flexible_context'))
            .to eq(
              keyword: { "render_as" => "linked", "html_dl" => true, "display_label" => { "default" => "Keyword" }, "admin_only" => false, "editor_only" => false },
              abstract: { "html_dl" => true, "display_label" => { "default" => "Abstract" }, "admin_only" => false, "editor_only" => false }
            )
        end
      end

      context 'when non-matching context is provided' do
        it 'excludes fields with different context requirements' do
          result = schema_loader.view_definitions_for(schema: Monograph.to_s, contexts: 'other_context')
          expect(result)
            .to eq(
              abstract: { "html_dl" => true, "display_label" => { "default" => "Abstract" }, "admin_only" => false, "editor_only" => false }
            )
          expect(result).not_to have_key(:context)
        end
      end
    end

    context 'when database is unavailable' do
      before do
        allow(Hyrax::FlexibleSchema).to receive(:find_by).and_raise(ActiveRecord::StatementInvalid, "Database error")
      end

      it 'returns empty hash when database query fails' do
        expect(schema_loader.view_definitions_for(schema: Monograph.to_s)).to eq({})
      end
    end

    context 'with version parameter' do
      it 'passes version to schema lookup' do
        expect(Hyrax::FlexibleSchema).to receive(:find_by).with(id: 2)
        schema_loader.view_definitions_for(schema: Monograph.to_s, version: 2)
      end
    end
  end

  describe 'AttributeDefinition name resolution' do
    let(:schema_with_names) do
      Hyrax::FlexibleSchema.create(
        profile: {
          'profile' => { 'responsibility_statement' => 'Test Profile', 'date_modified' => '2024-01-01' },
          'properties' => {
            'title_primary' => {
              'name' => 'title',
              'available_on' => { 'class' => ['Monograph'] },
              'range' => 'http://www.w3.org/2001/XMLSchema#string',
              'property_uri' => 'http://purl.org/dc/terms/title'
            },
            'description_key' => {
              'available_on' => { 'class' => ['Monograph'] },
              'range' => 'http://www.w3.org/2001/XMLSchema#string',
              'property_uri' => 'http://purl.org/dc/terms/description'
            }
          },
          'classes' => { 'Monograph' => {} }
        }
      )
    end

    context 'with name attribute' do
      it 'creates AttributeDefinition with name from config' do
        allow(Hyrax::FlexibleSchema).to receive(:find_by).and_return(schema_with_names)
        definitions = schema_loader.send(:definitions, 'Monograph', 1)

        title_definition = definitions.find { |d| d.name == :title }
        expect(title_definition).not_to be_nil
        expect(title_definition.name).to eq(:title)
      end
    end

    context 'without name attribute' do
      it 'creates AttributeDefinition with YAML key as name' do
        allow(Hyrax::FlexibleSchema).to receive(:find_by).and_return(schema_with_names)
        definitions = schema_loader.send(:definitions, 'Monograph', 1)

        description_definition = definitions.find { |d| d.name == :description_key }
        expect(description_definition).not_to be_nil
        expect(description_definition.name).to eq(:description_key)
      end
    end
  end
end
