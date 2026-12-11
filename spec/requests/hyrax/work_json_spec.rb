# frozen_string_literal: true

RSpec.describe "A work's JSON", type: :request do
  let(:editor) { create(:user) }
  let(:json) do
    get "/concern/monographs/#{work.id}.json"
    response.parsed_body
  end

  shared_examples 'a JSON response that honors admin_only and editor_only' do
    it 'leaves both restricted properties out for an anonymous visitor' do
      expect(json).to include('title' => ['Harbor survey'])
      expect(json.keys).not_to include(admin_field, editor_field)
    end

    it 'gives an editor of the work the editor_only property but not the admin_only one' do
      login_as editor

      expect(json).to have_key(editor_field)
      expect(json).not_to have_key(admin_field)
    end

    it 'gives an admin by group both restricted properties' do
      login_as create(:admin)

      expect(json.keys).to include(admin_field, editor_field)
    end

    it 'gives an admin by role both restricted properties' do
      login_as create(:user).tap { |admin| admin.roles << Role.find_or_create_by(name: 'admin') }

      expect(json.keys).to include(admin_field, editor_field)
    end

    it 'keeps id and version and leaves has_model out' do
      expect(json).to include('id' => work.id.to_s)
      expect(json).to have_key('version')
      expect(json).not_to have_key('has_model')
    end
  end

  context 'with flexible metadata', if: Hyrax.config.flexible? do
    let(:admin_field) { 'keyword' }
    let(:editor_field) { 'subject' }
    let(:base_profile) { YAML.safe_load_file(Hyrax::Schema.m3_schema_loader.config_paths.first.to_s) }
    let(:profile) { restrict(restrict(base_profile, admin_field, 'admin_only'), editor_field, 'editor_only') }
    let(:work) do
      valkyrie_create(:monograph, title: ['Harbor survey'], keyword: ['harbors'], subject: ['maps'],
                                  visibility_setting: 'open', edit_users: [editor])
    end

    def restrict(profile, name, flag)
      profile.deep_dup.tap { |restricted| restricted['properties'][name]['indexing'] = Array(restricted['properties'][name]['indexing']) + [flag] }
    end

    def save_profile(profile)
      Hyrax::FlexibleSchema.new(profile:).save(validate: false)
    end

    before { save_profile(profile) }

    it_behaves_like 'a JSON response that honors admin_only and editor_only'

    context 'when a later profile version drops a property the work was saved with' do
      before do
        work
        save_profile(profile.deep_dup.tap { |later| later['properties'].delete(admin_field) })
      end

      it "still leaves it out by the work's own version" do
        expect(json).not_to have_key(admin_field)
      end
    end

    context 'when a later profile version restricts a property the work was saved with' do
      let(:profile) { restrict(base_profile, admin_field, 'admin_only') }

      before do
        work
        save_profile(restrict(profile, editor_field, 'editor_only'))
      end

      it 'leaves it out by the current version' do
        expect(json).to have_key('title')
        expect(json).not_to have_key(editor_field)
      end
    end
  end

  context 'without flexible metadata', unless: Hyrax.config.flexible? do
    let(:admin_field) { 'keyword' }
    let(:editor_field) { 'subject' }
    let(:work) do
      valkyrie_create(:monograph, title: ['Harbor survey'], keyword: ['harbors'], subject: ['maps'],
                                  visibility_setting: 'open', edit_users: [editor])
    end
    let(:loader) { Hyrax::SimpleSchemaLoader.new }

    before do
      flags = { admin_field => { 'admin_only' => true }, editor_field => { 'editor_only' => true } }
      allow(loader).to receive(:view_definitions_for).and_wrap_original do |original, **args|
        original.call(**args).merge(flags.transform_values(&:with_indifferent_access))
      end
      allow(Hyrax::Schema).to receive(:simple_schema_loader).and_return(loader)
    end

    it_behaves_like 'a JSON response that honors admin_only and editor_only'
  end
end
