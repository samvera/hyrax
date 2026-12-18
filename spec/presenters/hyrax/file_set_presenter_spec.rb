# frozen_string_literal: true
require 'iiif_manifest'

RSpec.describe Hyrax::FileSetPresenter do
  subject(:presenter) { described_class.new(solr_document, ability) }
  let(:solr_document) { SolrDocument.new(attributes) }
  let(:ability) { Ability.new(user) }
  let(:attributes) { Hyrax::ValkyrieIndexer.for(resource: file_set).to_solr }
  let(:user) { FactoryBot.create(:admin) }

  let(:file_set) do
    FactoryBot.valkyrie_create(:hyrax_file_set,
                               depositor: user.user_key,
                               edit_users: [user],
                               label: "filename.tif",
                               title: ["File title"])
  end

  describe '#define_dynamic_methods' do
    # Use a property the SolrDocument has no native reader for, so the reader
    # under test comes from #define_dynamic_methods rather than delegation. A
    # native attribute (e.g. alt_text) would make these pass even if the method
    # were removed.
    let(:attributes) do
      { "id" => '999', "has_model_ssim" => ["FileSet"],
        "schema_version_ssi" => '1', "practice_note_tesim" => ['a cat'], "shelf_mark_tesim" => ['MS.0951'],
        "shelf_number_ssi" => 'A12' }
    end
    let(:profile) do
      { 'properties' => {
        'practice_note' => { 'indexing' => ['practice_note_tesim'], 'multiple' => false },
        # A native SolrDocument attribute: the reader must NOT be redefined here,
        # or it would shadow the delegation MissingMethodBehavior provides.
        'contributor' => { 'indexing' => ['contributor_tesim'], 'multiple' => true },
        'creator_name' => { 'name' => 'name', 'available_on' => { 'properties' => ['creators'] }, 'indexing' => ['creators_name_tesim'], 'multiple' => true },
        'contributor_name' => { 'name' => 'name', 'available_on' => { 'properties' => ['contributors'] }, 'indexing' => ['contributors_name_tesim'], 'multiple' => true },
        'shelf_mark_optional' => { 'name' => 'shelf_mark', 'indexing' => ['shelf_mark_tesim'], 'multiple' => true },
        'shelf_number' => { 'indexing' => ['shelf_number_ssi'], 'multi_value' => true }
      } }
    end
    # The readers don't use the ability; stub it so this stays a DB-free unit test.
    let(:ability) { instance_double(Ability) }

    before { allow(Hyrax::FlexibleSchema).to receive(:current_version).and_return(profile) }

    it 'defines a reader for each indexed profile property' do
      expect(presenter).to respond_to(:practice_note)
    end

    it 'reads the indexed value off the Solr document' do
      expect(presenter.practice_note).to eq(['a cat'])
    end

    it "names a reader after the property's name, not its profile key" do
      expect(presenter.shelf_mark).to eq ['MS.0951']
    end

    it 'reads a property the profile declares multi_value as a list' do
      expect(presenter.shelf_number).to eq ['A12']
    end

    it 'names a compound subproperty reader after its key, since subproperties share generic names' do
      expect(presenter).to respond_to(:creator_name).and respond_to(:contributor_name)
      expect(presenter).not_to respond_to(:name)
    end

    it 'does not shadow properties the SolrDocument already delegates' do
      expect(presenter.class.instance_methods(false)).not_to include(:contributor)
    end

    it 'reads the flexible schema once, not once per property' do
      presenter
      expect(Hyrax::FlexibleSchema).to have_received(:current_version).once
    end
  end

  describe 'stats_path' do
    its(:stats_path) { is_expected.to eq Hyrax::Engine.routes.url_helpers.stats_file_path(id: file_set) }
  end

  describe "#to_s" do
    its(:to_s) { is_expected.to eq 'File title' }
  end

  describe "#human_readable_type" do
    its(:human_readable_type) { is_expected.to eq 'File Set' }
  end

  describe "#model_name" do
    its(:model_name) { is_expected.to be_kind_of ActiveModel::Name }
  end

  describe "#to_partial_path" do
    its(:to_partial_path) { is_expected.to eq 'hyrax/file_sets/file_set' }
  end

  describe "office_document?" do
    it { is_expected.not_to be_office_document }
  end

  describe "#user_can_perform_any_action?" do
    let(:current_ability) { ability }

    it 'is deprecated' do
      expect(Hyrax.deprecator(4)).to receive(:warn).at_least(:once)

      presenter.user_can_perform_any_action?
    end

    context 'when user can perform at least 1 action' do
      before do
        expect(ability).to receive(:can?).with(:edit, presenter.id).and_return false
        expect(ability).to receive(:can?).with(:destroy, presenter.id).and_return false
        expect(ability).to receive(:can?).with(:download, presenter.id).and_return true
      end

      its(:user_can_perform_any_action?) { is_expected.to eq true }
    end

    context 'when user cannot perform any action' do
      before do
        expect(ability).to receive(:can?).with(:edit, presenter.id).and_return false
        expect(ability).to receive(:can?).with(:destroy, presenter.id).and_return false
        expect(ability).to receive(:can?).with(:download, presenter.id).and_return false
      end

      its(:user_can_perform_any_action?) { is_expected.to eq false }
    end
  end

  describe "properties delegated to solr_document" do
    let(:solr_properties) do
      ["date_uploaded", "title_or_label",
       "contributor", "creator", "title", "description", "publisher",
       "subject", "language", "license", "format_label", "file_size",
       "height", "width", "filename", "well_formed", "page_count",
       "file_title", "last_modified", "original_checksum", "mime_type",
       "duration", "sample_rate", "alpha_channels", "original_file_id", "to_s"]
    end

    it "delegates to the solr_document" do
      solr_properties.each do |property|
        expect(solr_document).to receive(property.to_sym)
        presenter.send(property)
      end
    end

    it { is_expected.to respond_to(:depositor) }
    it { is_expected.to respond_to(:keyword) }
    it { is_expected.to respond_to(:date_created) }
    it { is_expected.to respond_to(:date_modified) }
    it { is_expected.to respond_to(:itemtype) }
    it { is_expected.to respond_to(:fetch) }
    it { is_expected.to respond_to(:first) }
    it { is_expected.to respond_to(:has?) }
  end

  describe '#link_name' do
    context "with a user who can view the file" do
      let(:file_set) do
        FactoryBot.valkyrie_create(:hyrax_file_set,
                                   read_users: [user],
                                   label: "filename.tif",
                                   title: ["File title"])
      end

      it "shows the title" do
        expect(presenter.link_name).to eq 'File title'
        expect(presenter.link_name).not_to eq 'filename.tif'
      end
    end

    context "with a user who cannot view the file" do
      let(:ability) { Ability.new(other_user) }
      let(:other_user) { FactoryBot.create(:user) }

      it "hides the title" do
        expect(presenter.link_name).to eq 'File'
      end
    end
  end

  describe '#tweeter' do
    it 'delegates the depositor as the user_key to TwitterPresenter.call' do
      expect(Hyrax::TwitterPresenter)
        .to receive(:twitter_handle_for)
        .with(user_key: solr_document.depositor)
        .and_return(:fake_result)

      expect(presenter.tweeter).to eq :fake_result
    end
  end

  describe "#event_class" do
    its(:event_class) { is_expected.to eq 'FileSet' }
  end

  describe '#events' do
    subject(:events) { presenter.events }

    let(:event_stream) { double('event stream') }
    let(:response) { double('response') }

    before do
      allow(presenter).to receive(:event_stream).and_return(event_stream)
    end

    it 'calls the event store' do
      allow(event_stream).to receive(:fetch).with(100).and_return(response)
      expect(events).to eq response
    end
  end

  describe '#event_stream' do
    let(:object_stream) { double('object_stream') }

    it 'returns a Nest stream' do
      expect(Hyrax::RedisEventStore).to receive(:for).with(Nest).and_return(object_stream)
      presenter.send(:event_stream)
    end
  end

  describe "characterization" do
    describe "#characterization_metadata" do
      it "only has set attributes are in the metadata" do
        expect(presenter.characterization_metadata).not_to have_key(:height)
        expect(presenter.characterization_metadata).not_to have_key(:page_count)
      end

      context "when height is set" do
        let(:attributes) { { height_is: '444' } }

        it "has set attributes are in the metadata" do
          expect(presenter.characterization_metadata[:height]).to eq '444'
          expect(presenter.characterization_metadata).not_to have_key(:page_count)
        end
      end
    end

    describe "#characterized?" do
      it { is_expected.not_to be_characterized }

      context "when height is set" do
        let(:attributes) { { height_is: '444' } }

        it { is_expected.to be_characterized }
      end

      context "when file_format is set" do
        let(:attributes) { { file_format_tesim: ['format'] } }

        it { is_expected.to be_characterized }
      end
    end

    describe "#label_for_term" do
      it "titleizes the input" do
        expect(presenter.label_for_term(:titleized_key)).to eq("Titleized Key")
      end
    end

    describe "with additional characterization metadata" do
      let(:additional_metadata) do
        {
          foo: ["bar"],
          fud: ["bars", "cars"]
        }
      end

      # this is a little absurd, but it's not clear to me what the interface is supposed to be
      # how do i actually inject additional metadata?
      before { allow(presenter).to receive(:additional_characterization_metadata).and_return(additional_metadata) } # rubocop:disable RSpec/SubjectStub

      it "adds the metadata" do
        expect(presenter).to be_characterized
        expect(subject.characterization_metadata[:foo]).to contain_exactly("bar")
        expect(subject.characterization_metadata[:fud]).to contain_exactly("bars", "cars")
      end
    end

    describe "characterization values" do
      before { allow(presenter).to receive(:characterization_metadata).and_return(mock_metadata) } # rubocop:disable RSpec/SubjectStub

      context "with a limited set of short values" do
        let(:mock_metadata) { { term: ["asdf", "qwer"] } }

        describe "#primary_characterization_values" do
          it "includes the characterization metadata" do
            expect(presenter.primary_characterization_values(:term))
              .to contain_exactly("asdf", "qwer")
          end
        end

        describe "#secondary_characterization_values" do
          it("is empty") { expect(presenter.secondary_characterization_values(:term)).to be_empty }
        end
      end

      context "with a value set exceeding the configured amount" do
        let(:mock_metadata) { { term: ["1", "2", "3", "4", "5", "6", "7", "8"] } }

        describe "#primary_characterization_values" do
          it "contains the configured number of values" do
            expect(presenter.primary_characterization_values(:term))
              .to contain_exactly("1", "2", "3", "4", "5")
          end
        end

        describe "#secondary_characterization_values" do
          it "includes the excess" do
            expect(presenter.secondary_characterization_values(:term))
              .to contain_exactly("6", "7", "8")
          end
        end
      end

      context "with values exceeding 250 characters" do
        let(:mock_metadata) { { term: [("a" * 251), "2", "3", "4", "5", "6", ("b" * 251)] } }

        describe "#primary_characterization_values" do
          it "truncates" do
            expect(presenter.primary_characterization_values(:term))
              .to contain_exactly(("a" * 247) + "...", "2", "3", "4", "5")
          end
        end

        describe "#secondary_characterization_values" do
          it "truncates" do
            expect(presenter.secondary_characterization_values(:term))
              .to contain_exactly("6", (("b" * 247) + "..."))
          end
        end
      end

      context "with a string as a value" do
        let(:mock_metadata) { { term: "string" } }

        describe "#primary_characterization_values" do
          it "contains the string value" do
            expect(presenter.primary_characterization_values(:term))
              .to contain_exactly("string")
          end
        end

        describe "#secondary_characterization_values" do
          it("is empty") { expect(presenter.secondary_characterization_values(:term)).to be_empty }
        end
      end

      context "with an integer as a value" do
        let(:mock_metadata) { { term: 1440 } }

        describe "#primary_characterization_values" do
          subject { presenter.primary_characterization_values(:term) }

          it { is_expected.to contain_exactly("1440") }
        end
      end
    end
  end

  describe 'IIIF integration' do
    def uri_segment_escape(uri)
      ActionDispatch::Journey::Router::Utils.escape_segment(uri)
    end

    subject(:presenter) { described_class.new(solr_document, ability, request) }

    let(:file) { FactoryBot.create(:uploaded_file) }
    let(:file_metadata) { FactoryBot.valkyrie_create(:file_metadata, :original_file, :with_file, file: file) }
    let(:file_set) { FactoryBot.valkyrie_create(:hyrax_file_set) }
    let(:request) { double('request', base_url: 'http://test.host') }
    let(:id) { "#{file_set.id}/files/#{file_metadata.id}/#{Digest::MD5.hexdigest(file_metadata.file.version_id)}" }

    describe "#display_image" do
      context 'without a file' do
        let(:id) { 'bogus' }

        its(:display_image) { is_expected.to be_nil }
      end

      context 'with a file' do
        let(:file_set) do
          FactoryBot.valkyrie_create(:hyrax_file_set,
                                     files: [file_metadata],
                                     original_file: file_metadata)
        end

        context "when the file is not an image" do
          let(:file) { FactoryBot.create(:uploaded_file, :audio) }

          its(:display_image) { is_expected.to be_nil }
        end

        context "when the file is an image" do
          its(:display_image) { is_expected.to be_instance_of IIIFManifest::DisplayImage }
          its(:display_image) { is_expected.to have_attributes(url: "http://test.host/images/#{uri_segment_escape(id)}/full/600,/0/default.jpg") }

          context 'format handling' do
            context 'when mime_type is nil' do
              before { allow(presenter).to receive(:mime_type).and_return(nil) }

              context 'with rgba alpha channels' do
                before { allow(presenter).to receive(:alpha_channels).and_return('rgba') }

                it 'returns image/png format' do
                  expect(presenter.display_image.format).to eq('image/png')
                end
              end

              context 'without rgba alpha channels' do
                before { allow(presenter).to receive(:alpha_channels).and_return(nil) }

                it 'returns image/jpeg format' do
                  expect(presenter.display_image.format).to eq('image/jpeg')
                end
              end
            end
          end

          context 'with custom image size default' do
            let(:custom_image_size) { '666,' }

            around do |example|
              default_image_size = Hyrax.config.iiif_image_size_default
              Hyrax.config.iiif_image_size_default = custom_image_size
              example.run
              Hyrax.config.iiif_image_size_default = default_image_size
            end

            its(:display_image) { is_expected.to be_instance_of IIIFManifest::DisplayImage }
            its(:display_image) { is_expected.to have_attributes(url: "http://test.host/images/#{uri_segment_escape(id)}/full/#{custom_image_size}/0/default.jpg") }
          end

          context 'with custom image url builder' do
            let(:id) { file_set.id.to_s }
            let(:custom_builder) do
              ->(file_id, base_url, _size, _format) { "#{base_url}/downloads/#{file_id.split('/').first}" }
            end

            around do |example|
              default_builder = Hyrax.config.iiif_image_url_builder
              Hyrax.config.iiif_image_url_builder = custom_builder
              example.run
              Hyrax.config.iiif_image_url_builder = default_builder
            end

            its(:display_image) { is_expected.to be_instance_of IIIFManifest::DisplayImage }
            its(:display_image) { is_expected.to have_attributes(url: "http://test.host/downloads/#{id.split('/').first}") }
          end

          context "when the user doesn't have permission to view the image" do
            let(:ability) { Ability.new(other_user) }
            let(:other_user) { FactoryBot.create(:user) }

            its(:display_image) { is_expected.to be_nil }
          end
        end
      end
    end

    describe "#iiif_endpoint" do
      subject { presenter.send(:iiif_endpoint, id) }

      before do
        allow(Hyrax.config).to receive(:iiif_image_server?).and_return(riiif_enabled)
      end

      context 'with iiif_image_server enabled' do
        let(:riiif_enabled) { true }

        its(:url) { is_expected.to eq "http://test.host/images/#{uri_segment_escape(id)}" }
        its(:profile) { is_expected.to eq 'http://iiif.io/api/image/2/level2.json' }

        context 'with a custom iiif image profile' do
          let(:custom_profile) { 'http://iiif.io/api/image/2/level1.json' }

          around do |example|
            default_profile = Hyrax.config.iiif_image_compliance_level_uri
            Hyrax.config.iiif_image_compliance_level_uri = custom_profile
            example.run
            Hyrax.config.iiif_image_compliance_level_uri = default_profile
          end

          its(:profile) { is_expected.to eq custom_profile }
        end
      end

      context 'with iiif_image_server disabled' do
        let(:riiif_enabled) { false }

        it { is_expected.to be nil }
      end
    end
  end

  describe "#parent" do
    let(:read_permission) { true }
    let(:edit_permission) { false }

    let(:active) do
      ::RDF::URI('http://fedora.info/definitions/1/0/access/ObjState#active')
    end

    let(:inactive) do
      ::RDF::URI('http://fedora.info/definitions/1/0/access/ObjState#inactive')
    end

    let(:file_set) do
      FactoryBot.valkyrie_create(:hyrax_file_set, read_groups: ['public'])
    end

    let(:file_set_inactive) do
      FactoryBot.valkyrie_create(:hyrax_file_set, read_groups: ['public'])
    end

    describe "active parent" do
      let(:read_permission) { true }
      let(:edit_permission) { false }
      let(:solr_document) { SolrDocument.new(Hyrax::ValkyrieIndexer.for(resource: file_set).to_solr) }
      let(:solr_document_work) { SolrDocument.new(Hyrax::ValkyrieIndexer.for(resource: parent).to_solr) }
      let(:request) { double(base_url: 'http://test.host') }
      let(:presenter) { described_class.new(solr_document, ability, request) }

      let!(:parent) do
        FactoryBot.valkyrie_create(:hyrax_work, :public, state: active, member_ids: [file_set.id])
      end

      before do
        allow(ability).to receive(:can?).with(:read, anything) do |_read, solr_doc|
          solr_document_work.id == solr_doc.id && read_permission
        end

        allow(ability).to receive(:can?).with(:edit, anything) do |_read, solr_doc|
          solr_document_work.id == solr_doc.id && edit_permission
        end
      end

      context "is created when parent work is active" do
        its(:parent) { is_expected.not_to be_nil }

        it "does not check who may view a suppressed work" do
          expect(Hyrax::SuppressedWorkAccess).not_to receive(:viewable_by?)
          presenter.parent
        end
      end
    end

    describe "inactive parent" do
      let(:read_permission) { true }
      let(:edit_permission) { false }
      let(:solr_document) { SolrDocument.new(Hyrax::ValkyrieIndexer.for(resource: file_set).to_solr) }
      let(:solr_document_work) { SolrDocument.new(Hyrax::ValkyrieIndexer.for(resource: parent).to_solr) }
      let(:request) { double(base_url: 'http://test.host') }
      let(:presenter) { described_class.new(solr_document, ability, request) }

      let!(:parent) do
        FactoryBot.valkyrie_create(:hyrax_work, :public, state: inactive, member_ids: [file_set.id])
      end

      before do
        allow(ability).to receive(:can?).with(:read, anything) do |_read, solr_doc|
          solr_document_work.id == solr_doc.id && read_permission
        end

        allow(ability).to receive(:can?).with(:edit, anything) do |_read, solr_doc|
          solr_document_work.id == solr_doc.id && edit_permission
        end
      end

      context "is created when parent work is active" do
        it "raises an error" do
          expect { presenter.parent }.to raise_error(Hyrax::WorkflowAuthorizationException)
        end
      end

      context "when the user deposited the parent work" do
        let!(:parent) do
          FactoryBot.valkyrie_create(:hyrax_work, :public, state: inactive, depositor: user.user_key, member_ids: [file_set.id])
        end

        its(:parent) { is_expected.not_to be_nil }
      end

      context "when the user can take a workflow action on the parent work" do
        before do
          allow(Hyrax::Workflow::PermissionQuery)
            .to receive(:scope_permitted_workflow_actions_available_for_current_state)
            .with(user: user, entity: having_attributes(id: parent.id.to_s))
            .and_return([instance_double(Sipity::WorkflowAction)])
        end

        its(:parent) { is_expected.not_to be_nil }
      end
    end
  end

  describe '#transcripts' do
    context 'without any transcript_ids' do
      it 'returns an empty array' do
        expect(presenter.transcripts).to be_empty
      end
    end

    context 'with transcript_ids' do
      let(:transcript) do
        FactoryBot.valkyrie_create(:hyrax_file_set)
      end

      before do
        allow(file_set).to receive(:transcript_ids).and_return [transcript.id]
      end

      it 'returns an array of solr documents' do
        expect(presenter.transcripts).not_to be_empty
        expect(presenter.transcripts.first).to be_a SolrDocument
      end
    end
  end

  describe '#transcript_url' do
    subject(:presenter) { described_class.new(solr_document, ability, request) }
    let(:request) { double('request', base_url: 'http://test.host') }

    context 'with a Valkyrie file set document' do
      let(:transcript) { SolrDocument.new(id: 'baz') }

      it 'returns the url to VTT file contents' do
        expect(presenter.transcript_url(transcript)).to eq "http://test.host/transcripts/baz.vtt"
      end
    end

    context 'with an ActiveFedora file set document' do
      let(:transcript) { SolrDocument.new(id: 'bar') }

      it 'returns the url to VTT file contents' do
        expect(presenter.transcript_url(transcript)).to eq "http://test.host/transcripts/bar.vtt"
      end
    end
  end

  describe '#language_code' do
    let(:transcript) { SolrDocument.new(language_tesim: language) }
    subject { presenter.language_code(transcript.language) }

    context 'when transcript has no language' do
      let(:language) { [] }

      it { is_expected.to be_nil }
    end

    context 'when transcript has language' do
      context 'with a 3-letter language code' do
        let(:language) { ['eng'] }

        it 'returns the 2-letter language code' do
          expect(subject).to eq('en')
        end
      end

      context 'with 2-letter language code' do
        let(:language) { ['en'] }

        it 'returns the 2-letter language code' do
          expect(subject).to eq('en')
        end
      end

      context 'with a URI' do
        let(:language) { ['http://id.loc.gov/vocabulary/iso639-3/zho'] }

        it 'returns the 2-letter language code' do
          expect(subject).to eq('zh')
        end
      end

      context 'with a language name' do
        let(:language) { ['German'] }

        it 'returns the 2-letter language code' do
          expect(subject).to eq('de')
        end
      end

      context 'with no parseable language' do
        let(:language) { ['xyz'] }

        it { is_expected.to be_nil }
      end
    end
  end
end
