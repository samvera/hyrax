# frozen_string_literal: true
RSpec.describe 'hyrax/collections/_show_descriptions.html.erb', type: :view do
  context 'displaying a custom collection' do
    let(:collection) do
      {
        id: '999',
        "has_model_ssim" => ["Collection"],
        "title_tesim" => ["Title 1"],
        'date_created_tesim' => '2000-01-01'
      }
    end
    let(:ability) { double }
    let(:solr_document) { SolrDocument.new(collection) }
    let(:presenter) { Hyrax::CollectionPresenter.new(solr_document, ability) }

    before do
      allow(presenter).to receive(:total_items).and_return(2)
      assign(:presenter, presenter)
    end

    it "draws the metadata fields for collection" do
      render
      expect(rendered).to have_content 'Date Created'
      expect(rendered).to include('itemprop="dateCreated"')
      expect(rendered).to have_content 'Total items'
      expect(rendered).to have_content '2'
    end

    context 'with a field the search record holds that the presenter does not name' do
      let(:collection) { super().merge('alternative_title_tesim' => ['Harbor Papers']) }

      it 'draws the field' do
        render

        expect(rendered).to have_css('#hyc-collection-metadata-alternative_title dd', text: 'Harbor Papers')
      end
    end

    it "draws the fields through an app's helpers written before the dynamic keyword" do
      view.singleton_class.prepend(Module.new do
        def collection_terms_with_values(presenter) = super(presenter)
        def collection_metadata_label(collection, field) = super(collection, field)
        def collection_metadata_value(collection, field) = super(collection, field)
      end)
      render

      expect(rendered).to have_content 'Date Created'
    end

    context 'with a contributor' do
      let(:collection) { super().merge('contributor_tesim' => ['Ada Lovelace']) }

      it 'links the contributor through the facet the catalog uses for it' do
        render

        href = CGI.unescape(Capybara.string(rendered).find_link('Ada Lovelace')['href'])
        expect(href).to include('f[contributor_sim][]=Ada Lovelace')
      end
    end
  end

  context 'displaying a controlled term' do
    let(:collection) do
      {
        id: '999',
        "has_model_ssim" => ["Collection"],
        "title_tesim" => ["Title 1"],
        "resource_type_tesim" => ["local_auth_123"]
      }.merge(labels)
    end
    let(:solr_document) { SolrDocument.new(collection) }
    let(:presenter) { Hyrax::CollectionPresenter.new(solr_document, double) }

    let(:config) do
      CatalogController.blacklight_config.deep_copy.tap do |blacklight|
        blacklight.add_facet_field('resource_type_label_sim') unless blacklight.facet_fields.key?('resource_type_label_sim')
      end
    end
    let(:href) { CGI.unescape(Capybara.string(rendered).find_link(link_text)['href']) }

    before do
      allow(presenter).to receive(:total_items).and_return(0)
      allow(CatalogController).to receive(:new).and_return(instance_double(CatalogController, blacklight_config: config))
      assign(:presenter, presenter)
    end

    context 'when the document carries an indexed label' do
      let(:labels) { { "resource_type_label_tesim" => ["Opaque Term"] } }

      it 'shows the label rather than the id it stores' do
        render

        expect(rendered).to have_content 'Opaque Term'
        expect(rendered).not_to have_content 'local_auth_123'
      end

      context 'with the catalog faceting it on labels' do
        let(:link_text) { 'Opaque Term' }

        it 'links the label through the label facet' do
          render

          expect(href).to include('f[resource_type_label_sim][]=Opaque Term')
        end
      end
    end

    context 'when the collection was indexed before labels existed' do
      let(:labels) { {} }

      it 'shows the stored id rather than rendering blank' do
        render

        expect(rendered).to have_content 'local_auth_123'
      end

      context 'with the catalog faceting it on labels' do
        let(:link_text) { 'local_auth_123' }

        it 'links the stored id through its own facet' do
          render

          expect(href).to include('f[resource_type_sim][]=local_auth_123')
        end
      end
    end
  end

  context 'with Hyrax.config.collection_terms on a collection saved under the flexible profile' do
    let(:solr_document) do
      SolrDocument.new('id' => 'c1', 'has_model_ssim' => [Hyrax.config.collection_model], 'schema_version_ssi' => '1',
                       'title_tesim' => ['Harbor Records'], 'abstract_tesim' => ['Maps of the harbor.'], 'call_number_tesim' => ['MS.0951'])
    end
    let(:presenter) { Hyrax::CollectionPresenter.new(solr_document, Ability.new(nil)) }

    before do
      on_collections = { 'class' => [Hyrax.config.collection_model] }
      allow(Hyrax::FlexibleSchema).to receive_messages(
        current_version: { 'properties' => {
          'abstract' => { 'available_on' => on_collections, 'indexing' => ['abstract_tesim'], 'data_type' => 'array',
                          'display_label' => { 'default' => 'Summary' }, 'view' => { 'html_dl' => true } },
          'call_number' => { 'available_on' => on_collections, 'indexing' => ['call_number_tesim'], 'data_type' => 'array', 'view' => { 'html_dl' => true } }
        } },
        current_schema_id: 1
      )
      allow(view).to receive(:current_user).and_return(nil)
      allow(Hyrax.config).to receive(:collection_terms).and_return(%i[call_number title abstract])
      assign(:presenter, presenter)
    end

    after do
      %i[abstract call_number].each do |reader|
        Hyrax::CollectionPresenter.send(:remove_method, reader) if Hyrax::CollectionPresenter.method_defined?(reader, false)
      end
      Hyrax::CollectionPresenter.profile_readers.clear
    end

    it "lists the configured fields the profile has, in order, with the profile's labels" do
      render

      expect(Capybara.string(rendered).all('dt').map { |term| term.text.strip }).to eq ['Call number', 'Summary']
      expect(rendered).to have_css('dd', text: 'MS.0951')
    end
  end
  context 'with no collection_terms on a collection saved under the flexible profile' do
    let(:solr_document) do
      SolrDocument.new('id' => 'c1', 'has_model_ssim' => [Hyrax.config.collection_model], 'schema_version_ssi' => '1',
                       'title_tesim' => ['Harbor Records'], 'abstract_tesim' => ['Maps of the harbor.'], 'call_number_tesim' => ['MS.0951'])
    end
    let(:presenter) { Hyrax::CollectionPresenter.new(solr_document, Ability.new(nil)) }

    before do
      on_collections = { 'class' => [Hyrax.config.collection_model] }
      allow(Hyrax::FlexibleSchema).to receive_messages(
        current_version: { 'properties' => {
          'call_number' => { 'available_on' => on_collections, 'indexing' => ['call_number_tesim'], 'data_type' => 'array', 'view' => { 'html_dl' => true } },
          'abstract' => { 'available_on' => on_collections, 'indexing' => ['abstract_tesim'], 'data_type' => 'array',
                          'display_label' => { 'default' => 'Summary' }, 'view' => { 'html_dl' => true } }
        } },
        current_schema_id: 1
      )
      allow(view).to receive(:current_user).and_return(nil)
      allow(presenter).to receive(:total_items).and_return(2)
      assign(:presenter, presenter)
    end

    after do
      %i[abstract call_number].each do |reader|
        Hyrax::CollectionPresenter.send(:remove_method, reader) if Hyrax::CollectionPresenter.method_defined?(reader, false)
      end
      Hyrax::CollectionPresenter.profile_readers.clear
    end

    def row_labels
      Capybara.string(rendered).all('dt').map { |term| term.text.strip }
    end

    it "lists the presenter's terms with values" do
      render

      expect(row_labels).to eq ['Total items', 'Size']
    end

    it "lists the summary rows, then the profile's properties in profile order with the profile's labels, when rendered with dynamic" do
      render partial: 'hyrax/collections/show_descriptions', locals: { dynamic: true }

      expect(row_labels).to eq ['Total items', 'Size', 'Call number', 'Summary']
    end
  end
end
