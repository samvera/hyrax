# frozen_string_literal: true
def new_state
  Blacklight::SearchState.new({}, CatalogController.blacklight_config)
end

RSpec.describe HyraxHelper, type: :helper do
  describe "show_transfer_request_title" do
    let(:sender) { FactoryBot.create(:user) }
    let(:user) { FactoryBot.create(:user) }

    context "when work is canceled" do
      let(:request) do
        instance_double(ProxyDepositRequest,
                        deleted_work?: false,
                        canceled?: true,
                        to_s: 'Test work')
      end

      subject { helper.show_transfer_request_title request }

      it { expect(subject).to eq 'Test work' }
    end
  end

  describe '#render_notifications' do
    let(:mailbox) { double('mailbox', unread_count: unread_count, label: 'Foobar') }

    subject { helper.render_notifications(user: nil) }

    before do
      allow(UserMailbox).to receive(:new).and_return(mailbox)
    end

    context 'with unread messages' do
      let(:unread_count) { 10 }

      it 'renders with badge-danger and is visible' do
        expect(subject).to eq '<a aria-description="Foobar" class="notify-number nav-link" href="/notifications">' \
                              '<span class="fa fa-bell" aria-label="Notifications"></span>' \
                              "\n" \
                              '<span class="count badge badge-danger">10</span></a>'
      end
    end

    context 'with no unread messages' do
      let(:unread_count) { 0 }

      it 'renders with badge-secondary and is invisible' do
        expect(subject).to eq '<a aria-description="Foobar" class="notify-number nav-link" href="/notifications">' \
                              '<span class="fa fa-bell" aria-label="Notifications"></span>' \
                              "\n" \
                              '<span class="count badge invisible badge-secondary">0</span></a>'
      end
    end
  end

  describe '#available_translations' do
    subject { helper.available_translations }

    it do
      is_expected.to eq('de' => 'Deutsch',
                        'en' => 'English',
                        'es' => 'Español',
                        'fr' => 'Français',
                        'it' => 'Italiano',
                        'pt-BR' => 'Português do Brasil',
                        'zh' => '中文')
    end
  end

  describe '#available_admin_sets_for_creating_works' do
    let(:ability) { instance_double(Ability) }
    let(:query_service) { instance_double('query_service') }
    let(:metadata_adapter) { instance_double('metadata_adapter') }

    before do
      allow(Flipflop).to receive(:assign_admin_set?).and_return(true)
      allow(Hyrax).to receive(:query_service).and_return(query_service)
      allow(Hyrax).to receive(:metadata_adapter).and_return(metadata_adapter)
    end

    context 'when depositable admin sets are available' do
      let(:source_ids) { ['z-admin-set', Hyrax::AdminSetCreateService::DEFAULT_ID, 'a-admin-set'] }
      let(:solr_query_service) { instance_double(Hyrax::SolrQueryService) }
      let(:solr_documents) do
        [
          { 'id' => 'z-admin-set', 'title_tesim' => ['Zeta Admin Set'] },
          { 'id' => Hyrax::AdminSetCreateService::DEFAULT_ID, 'title_tesim' => ['Default Admin Set'] },
          { 'id' => 'a-admin-set', 'title_tesim' => ['Alpha Admin Set'] }
        ]
      end

      before do
        allow(Hyrax::Collections::PermissionsService)
          .to receive(:source_ids_for_deposit)
          .with(ability:, source_type: 'admin_set')
          .and_return(source_ids)
        allow(Hyrax::AdminSetCreateService)
          .to receive(:default_admin_set?) do |id:|
            id == Hyrax::AdminSetCreateService::DEFAULT_ID
          end
        allow(Hyrax::SolrQueryService).to receive(:new).and_return(solr_query_service)
        allow(solr_query_service).to receive(:with_ids).with(ids: source_ids).and_return(solr_query_service)
        allow(solr_query_service)
          .to receive(:with_field_pairs)
          .with(
            field_pairs: {
              has_model_ssim: Hyrax::ModelRegistry.admin_set_rdf_representations.join(',')
            },
            type: 'terms'
          )
          .and_return(solr_query_service)
        allow(solr_query_service)
          .to receive(:solr_documents)
          .with(rows: source_ids.length, fl: 'id,title_tesim')
          .and_return(solr_documents)
      end

      it 'builds admin set options from Solr without loading repository objects by id' do
        expect(query_service).not_to receive(:find_many_by_ids)

        expect(helper.available_admin_sets_for_creating_works(ability:)).to eq(
          [
            ['Default Admin Set', Hyrax::AdminSetCreateService::DEFAULT_ID],
            ['Alpha Admin Set', 'a-admin-set'],
            ['Zeta Admin Set', 'z-admin-set']
          ]
        )
      end
    end

    context 'when there are no depositable admin sets' do
      before do
        allow(Hyrax::Collections::PermissionsService)
          .to receive(:source_ids_for_deposit)
          .with(ability:, source_type: 'admin_set')
          .and_return([])
      end

      it 'returns an empty list without querying Solr' do
        expect(Hyrax::SolrQueryService).not_to receive(:new)
        expect(query_service).not_to receive(:find_many_by_ids)

        expect(helper.available_admin_sets_for_creating_works(ability:)).to eq([])
      end
    end

    context 'when some depositable admin sets are missing from Solr' do
      let(:source_ids) { [Hyrax::AdminSetCreateService::DEFAULT_ID, 'missing-admin-set'] }
      let(:solr_query_service) { instance_double(Hyrax::SolrQueryService) }
      let(:missing_admin_set) { instance_double('resource', title: ['Set B'], id: 'missing-admin-set') }
      let(:solr_documents) do
        [
          { 'id' => Hyrax::AdminSetCreateService::DEFAULT_ID, 'title_tesim' => ['Default Admin Set'] }
        ]
      end

      before do
        allow(Hyrax::Collections::PermissionsService)
          .to receive(:source_ids_for_deposit)
          .with(ability:, source_type: 'admin_set')
          .and_return(source_ids)
        allow(Hyrax::AdminSetCreateService)
          .to receive(:default_admin_set?) do |id:|
            id == Hyrax::AdminSetCreateService::DEFAULT_ID
          end
        allow(Hyrax::SolrQueryService).to receive(:new).and_return(solr_query_service)
        allow(solr_query_service).to receive(:with_ids).with(ids: source_ids).and_return(solr_query_service)
        allow(solr_query_service)
          .to receive(:with_field_pairs)
          .with(
            field_pairs: {
              has_model_ssim: Hyrax::ModelRegistry.admin_set_rdf_representations.join(',')
            },
            type: 'terms'
          )
          .and_return(solr_query_service)
        allow(solr_query_service)
          .to receive(:solr_documents)
          .with(rows: source_ids.length, fl: 'id,title_tesim')
          .and_return(solr_documents)
        allow(query_service)
          .to receive(:find_many_by_ids)
          .with(ids: ['missing-admin-set'])
          .and_return([missing_admin_set])
      end

      it 'falls back to repository objects for admin sets that are not indexed yet' do
        expect(helper.available_admin_sets_for_creating_works(ability:)).to eq(
          [
            ['Default Admin Set', Hyrax::AdminSetCreateService::DEFAULT_ID],
            ['Set B', 'missing-admin-set']
          ]
        )
      end
    end

    context 'with a Postgres metadata adapter' do
      let(:metadata_adapter) { Valkyrie::MetadataAdapter.find(:postgres_adapter) }
      let(:source_ids) { ['z-admin-set', Hyrax::AdminSetCreateService::DEFAULT_ID, 'a-admin-set'] }
      let(:admin_sets) do
        [
          instance_double('resource', title: ['Zeta Admin Set'], id: 'z-admin-set'),
          instance_double('resource', title: ['Default Admin Set'], id: Hyrax::AdminSetCreateService::DEFAULT_ID),
          instance_double('resource', title: ['Alpha Admin Set'], id: 'a-admin-set')
        ]
      end

      before do
        allow(Hyrax::Collections::PermissionsService)
          .to receive(:source_ids_for_deposit)
          .with(ability:, source_type: 'admin_set')
          .and_return(source_ids)
        allow(Hyrax::AdminSetCreateService)
          .to receive(:default_admin_set?) do |id:|
            id == Hyrax::AdminSetCreateService::DEFAULT_ID
          end
        allow(query_service).to receive(:find_many_by_ids).with(ids: source_ids).and_return(admin_sets)
      end

      it 'builds admin set options from Postgres without querying Solr' do
        expect(Hyrax::SolrQueryService).not_to receive(:new)

        expect(helper.available_admin_sets_for_creating_works(ability:)).to eq(
          [
            ['Default Admin Set', Hyrax::AdminSetCreateService::DEFAULT_ID],
            ['Alpha Admin Set', 'a-admin-set'],
            ['Zeta Admin Set', 'z-admin-set']
          ]
        )
      end
    end
  end

  context 'link helpers' do
    before do
      allow(helper).to receive(:search_action_path) do |*args|
        search_catalog_path(*args)
      end
      allow(helper).to receive(:search_state).and_return(new_state)
    end

    describe "#link_to_value_facet" do
      let(:config) do
        CatalogController.blacklight_config.deep_copy.tap do |blacklight|
          blacklight.add_facet_field('resource_type_label_sim') unless blacklight.facet_fields.key?('resource_type_label_sim')
        end
      end
      let(:anchor) { Nokogiri::HTML.fragment(link).at_css('a') }
      let(:href) { CGI.unescape(anchor['href']) }

      before do
        allow(helper).to receive(:blacklight_config).and_return(Blacklight::Configuration.new)
        allow(CatalogController).to receive(:new).and_return(instance_double(CatalogController, blacklight_config: config))
      end

      context "with an indexed label the catalog facets on" do
        let(:link) { helper.link_to_value_facet('summertime', 'Pink Pajamas', 'resource_type_sim') }

        it "links the label through the label facet" do
          expect(anchor.text).to eq 'Pink Pajamas'
          expect(href).to include('f[resource_type_label_sim][]=Pink Pajamas')
          expect(href).not_to include('f[resource_type_sim]')
        end
      end

      context "with no indexed label, as on a document indexed before labels" do
        let(:link) { helper.link_to_value_facet('summertime', nil, 'resource_type_sim') }

        it "links the stored value through its own facet" do
          expect(anchor.text).to eq 'summertime'
          expect(href).to include('f[resource_type_sim][]=summertime')
        end
      end

      context "when the catalog has no label facet for the field" do
        let(:link) { helper.link_to_value_facet('car-1', 'Car', 'vehicle_type_sim') }

        before { config.add_facet_field('vehicle_type_sim') }

        it "shows the label and links the stored value through its own facet" do
          expect(anchor.text).to eq 'Car'
          expect(href).to include('f[vehicle_type_sim][]=car-1')
        end
      end

      context "when the catalog facets on neither the label nor the stored value" do
        let(:link) { helper.link_to_value_facet('car-1', 'Car', 'vehicle_type_sim') }

        it "shows the label without a link, since Blacklight drops a filter on an unregistered facet" do
          expect(link).to eq 'Car'
        end

        context "with no label and markup in the stored value" do
          let(:link) { helper.link_to_value_facet('<b>car</b>', nil, 'vehicle_type_sim') }

          it "shows the stored value escaped" do
            expect(link).to eq '&lt;b&gt;car&lt;/b&gt;'
          end
        end
      end
    end

    describe "#link_to_facet_list" do
      context "with values" do
        subject { helper.link_to_facet_list(['car', 'truck'], 'vehicle_type') }

        it "joins the values" do
          expect(helper).to receive(:search_state).exactly(2).times
          car_link   = search_catalog_path(f: { 'vehicle_type_sim' => ['car'] })
          truck_link = search_catalog_path(f: { 'vehicle_type_sim' => ['truck'] })
          expect(subject).to eq "<a href=\"#{car_link}\">car</a>, <a href=\"#{truck_link}\">truck</a>"
          expect(subject).to be_html_safe
        end
      end

      context "without values" do
        subject { helper.link_to_facet_list([], 'vehicle_type') }

        it "shows the default text" do
          expect(subject).to eq "No value entered"
        end
      end
    end

    describe '#index_field_link' do
      let(:args) do
        {
          config: { field_name: 'contributor' },
          value: ['Fritz Lang', 'Mel Brooks']
        }
      end

      subject { helper.index_field_link(args) }

      it 'returns a link' do
        expect(subject).to be_html_safe
        expect(subject).to eq '<a href="/catalog?q=%22Fritz+Lang%22&amp;search_field=contributor">Fritz Lang</a>, ' \
                            + '<a href="/catalog?q=%22Mel+Brooks%22&amp;search_field=contributor">Mel Brooks</a>'
      end
    end
  end

  describe "#link_to_each_facet_field" do
    subject { helper.link_to_each_facet_field(options) }

    context "with helper_facet and default separator" do
      let(:options) { { config: { helper_facet: "document_types_sim".to_sym }, value: ["Imaging > Object Photography"] } }

      it do
        is_expected.to eq("<a href=\"/catalog?f%5Bdocument_types_sim%5D%5B%5D=Imaging\">" \
                             "Imaging</a> &gt; " \
                             "<a href=\"/catalog?f%5Bdocument_types_sim%5D%5B%5D=Object+Photography\">Object Photography</a>")
      end
    end

    context "with helper_facet and optional separator" do
      let(:options) { { config: { helper_facet: "document_types_sim".to_sym, separator: " : " }, value: ["Imaging : Object Photography"] } }

      it do
        is_expected.to eq("<a href=\"/catalog?f%5Bdocument_types_sim%5D%5B%5D=Imaging\">" \
                             "Imaging</a> : " \
                             "<a href=\"/catalog?f%5Bdocument_types_sim%5D%5B%5D=Object+Photography\">Object Photography</a>")
      end
    end

    context "with :output_separator" do
      let(:options) do
        { config: { helper_facet: "document_types_sim".to_sym, output_separator: ' ~ ', separator: ":" }, value: ["Imaging : Object Photography"] }
      end

      it do
        is_expected.to eq("<a href=\"/catalog?f%5Bdocument_types_sim%5D%5B%5D=Imaging\">" \
                             "Imaging</a> ~ " \
                             "<a href=\"/catalog?f%5Bdocument_types_sim%5D%5B%5D=Object+Photography\">Object Photography</a>")
      end
    end

    context "with :no_spaces_around_separator" do
      let(:options) do
        { config: { helper_facet: "document_types_sim".to_sym, output_separator: '~', separator: ":" }, value: ["Imaging : Object Photography"] }
      end

      it do
        is_expected.to eq("<a href=\"/catalog?f%5Bdocument_types_sim%5D%5B%5D=Imaging\">" \
                             "Imaging</a>~" \
                             "<a href=\"/catalog?f%5Bdocument_types_sim%5D%5B%5D=Object+Photography\">Object Photography</a>")
      end
    end
  end

  describe "#collection_thumbnail" do
    let(:document) { SolrDocument.new(has_model_ssim: ['Collection']) }

    subject { helper.collection_thumbnail(document) }

    it { is_expected.to eq '<span class="fa fa-cubes collection-icon-search"></span>' }
  end

  describe "#link_to_telephone" do
    subject { helper.link_to_telephone(user) }

    context "when user is set" do
      let(:user) { mock_model(User, telephone: '867-5309') }

      it { is_expected.to eq "<a href=\"wtai://wp/mc;867-5309\">867-5309</a>" }
    end
    context "when user is not set" do
      let(:user) { nil }

      it { is_expected.to be_nil }
    end
  end

  describe "#current_search_parameters" do
    context "when the user is not in the dashboard" do
      it "is whatever q is" do
        allow(helper).to receive(:params).and_return(controller: "catalog", q: "foo")
        expect(helper.current_search_parameters).to eq("foo")
      end
    end

    context "when the user is on any dashboard page" do
      it "is ignored on dashboard" do
        allow(helper).to receive(:params).and_return(controller: "hyrax/dashboard", q: "foo")
        expect(helper.current_search_parameters).to be_nil
      end

      it "is ignored on dashboard works, collections, highlights and shares" do
        allow(helper).to receive(:params).and_return(controller: "hyrax/my/works", q: "foo")
        expect(helper.current_search_parameters).to be_nil
        allow(helper).to receive(:params).and_return(controller: "hyrax/my/collections", q: "foo")
        expect(helper.current_search_parameters).to be_nil
        allow(helper).to receive(:params).and_return(controller: "hyrax/my/highlights", q: "foo")
        expect(helper.current_search_parameters).to be_nil
        allow(helper).to receive(:params).and_return(controller: "hyrax/my/shares", q: "foo")
        expect(helper.current_search_parameters).to be_nil
      end
    end
  end

  describe "#search_form_action" do
    context "when the user is not in the dashboard" do
      it "returns the catalog index path" do
        allow(helper).to receive(:params).and_return(controller: "foo")
        expect(helper.search_form_action).to eq(search_catalog_path)
      end
    end

    context "when the user is on the dashboard page" do
      it "defaults to My Works" do
        allow(helper).to receive(:params).and_return(controller: "hyrax/dashboard")
        expect(helper.search_form_action).to eq(hyrax.my_works_path)
      end
    end

    context "when the user is on the 'all works' tab on the dashboard page" do
      it "returns the dashboard works path" do
        allow(helper).to receive(:params).and_return(controller: "hyrax/dashboard/works")
        expect(helper.search_form_action).to eq(hyrax.dashboard_works_path)
      end
    end

    context "when the user is on the my works page" do
      it "returns the my dashboard works path" do
        allow(helper).to receive(:params).and_return(controller: "hyrax/my/works")
        expect(helper.search_form_action).to eq(hyrax.my_works_path)
      end
    end

    context "when the user is on the my collections page" do
      it "returns the my dashboard collections path" do
        allow(helper).to receive(:params).and_return(controller: "hyrax/my/collections")
        expect(helper.search_form_action).to eq(hyrax.my_collections_path)
      end
    end

    context "when the user is on the all collections page" do
      it "returns the all dashboard collections path" do
        allow(helper).to receive(:params).and_return(controller: "hyrax/dashboard/collections")
        expect(helper.search_form_action).to eq(hyrax.dashboard_collections_path)
      end
    end

    context "when the user is on the my highlights page" do
      it "returns the my dashboard highlights path" do
        allow(helper).to receive(:params).and_return(controller: "hyrax/my/highlights")
        expect(helper.search_form_action).to eq(hyrax.dashboard_highlights_path)
      end
    end

    context "when the user is on the my shares page" do
      it "returns the my dashboard shares path" do
        allow(helper).to receive(:params).and_return(controller: "hyrax/my/shares")
        expect(helper.search_form_action).to eq(hyrax.dashboard_shares_path)
      end
    end
  end

  describe '#zotero_label' do
    subject { helper }

    it { is_expected.to respond_to(:zotero_label) }
  end

  describe "#iconify_auto_link" do
    let(:text)              { 'Foo < http://www.example.com. & More text' }
    let(:linked_text)       { 'Foo &lt; <a target="_blank" rel="noopener noreferrer" href="http://www.example.com"><span class="fa fa-external-link"></span> http://www.example.com</a>. &amp; More text' }
    let(:document)          { SolrDocument.new(has_model_ssim: ['GenericWork'], id: 512, title_tesim: text, description_tesim: text) }
    let(:blacklight_config) { CatalogController.blacklight_config }

    before do
      allow(controller).to receive(:action_name).and_return('index')
      allow(helper).to receive(:blacklight_config).and_return(blacklight_config)
    end
    it "boring String argument" do
      expect(helper.iconify_auto_link('no escapes or links necessary')).to eq 'no escapes or links necessary'
      expect(helper.iconify_auto_link('no escapes or links necessary', false)).to eq 'no escapes or links necessary'
    end
    context "interesting String argument" do
      subject { helper.iconify_auto_link(text) }

      it "escapes input" do
        expect(subject).to start_with('Foo &lt;').and end_with('. &amp; More text')
      end
      it "adds links" do
        expect(subject).to include('<a target="_blank" rel="noopener noreferrer" href="http://www.example.com">')
      end
      it "adds icons" do
        expect(subject).to include('class="fa fa-external-link"')
      end
    end

    context "when using a hash argument" do
      subject { helper.iconify_auto_link(arg) }

      describe "auto-linking in the title" do
        let(:arg) { { document: document, value: [text], config: blacklight_config.index_fields['title_tesim'], field: 'title_tesim' } }

        it { is_expected.to eq(linked_text) }
      end

      describe "auto-linking in the description" do
        let(:arg) { { document: document, value: [text], config: blacklight_config.index_fields['description_tesim'], field: 'description_tesim' } }

        it { is_expected.to eq(linked_text) }
      end
    end
  end

  describe "#render_html_index_value" do
    it "strips tags and renders a plain-text snippet" do
      html = '<h3>Title</h3><p>Body <strong>bold</strong> text.</p>'
      expect(helper.render_html_index_value(html)).to eq('Title Body bold text.')
    end

    it "decodes HTML entities" do
      expect(helper.render_html_index_value('<p>Bruce McLean&rsquo;s work</p>')).to eq('Bruce McLean’s work')
    end

    it "does not glue words across block boundaries" do
      expect(helper.render_html_index_value('<li>one</li><li>two</li>')).to eq('one two')
    end

    it "truncates long values" do
      result = helper.render_html_index_value("<p>#{'word ' * 100}</p>")
      expect(result.length).to be <= 230
      expect(result).to end_with('...')
    end

    it "honors a per-field truncation length from the field config" do
      arg = { value: ["<p>#{'word ' * 100}</p>"], config: double(search_results_truncate: 20) }
      expect(helper.render_html_index_value(arg).length).to be <= 20
    end

    it "skips truncation when search_results_truncate is false" do
      arg = { value: ["<p>#{'word ' * 100}</p>"], config: double(search_results_truncate: false) }
      result = helper.render_html_index_value(arg)
      expect(result.length).to be > 230
      expect(result).not_to end_with('...')
    end

    it "strips markup that arrives as escaped entities" do
      expect(helper.render_html_index_value('&lt;em&gt;hi&lt;/em&gt; there')).to eq('hi there')
    end

    it "falls back to the default length for a non-integer truncation value" do
      arg = { value: ["<p>#{'word ' * 100}</p>"], config: double(search_results_truncate: 'oops') }
      result = helper.render_html_index_value(arg)
      expect(result.length).to be <= 230
      expect(result).to end_with('...')
    end

    it "falls back to the default length for a non-positive truncation value" do
      arg = { value: ["<p>#{'word ' * 100}</p>"], config: double(search_results_truncate: 0) }
      result = helper.render_html_index_value(arg)
      expect(result.length).to be <= 230
      expect(result).to end_with('...')
    end

    it "coerces a numeric string truncation value" do
      arg = { value: ["<p>#{'word ' * 100}</p>"], config: double(search_results_truncate: '20') }
      expect(helper.render_html_index_value(arg).length).to be <= 20
    end

    it "accepts Blacklight's hash form with a :value array" do
      arg = { value: ['<p>Hello <em>world</em></p>'], field: 'narrative_tesim' }
      expect(helper.render_html_index_value(arg)).to eq('Hello world')
    end

    it "returns an empty string for blank values" do
      expect(helper.render_html_index_value(nil)).to eq('')
      expect(helper.render_html_index_value(value: [])).to eq('')
    end
  end

  describe "#license_links" do
    it "maps the url to a link with a label" do
      expect(helper.license_links(
               value: ["http://creativecommons.org/publicdomain/zero/1.0/"]
             )).to eq("<a href=\"http://creativecommons.org/publicdomain/zero/1.0/\">Creative Commons CC0 1.0 Universal</a>")
    end

    it "converts multiple licenses to a sentence" do
      expect(helper.license_links(
               value: ["http://creativecommons.org/publicdomain/zero/1.0/",
                       "http://creativecommons.org/publicdomain/mark/1.0/",
                       "http://www.europeana.eu/portal/rights/rr-r.html"]
             )).to eq("<a href=\"http://creativecommons.org/publicdomain/zero/1.0/\">Creative Commons CC0 1.0 Universal</a>, " \
               "<a href=\"http://creativecommons.org/publicdomain/mark/1.0/\">Creative Commons Public Domain Mark 1.0</a>, " \
               "and <a href=\"http://www.europeana.eu/portal/rights/rr-r.html\">All rights reserved</a>")
    end

    it "renders an off-authority free-text value as plain text" do
      expect(helper.license_links(value: ["All rights reserved"]))
        .to eq("All rights reserved")
    end

    it "renders a non-URI single token as plain text rather than a relative link" do
      # `URI.parse("moomin")` does not raise — it returns a URI::Generic with
      # no scheme. We must not turn that into `<a href="moomin">`.
      expect(helper.license_links(value: ["moomin"])).to eq("moomin")
    end

    it "renders a value with an unsafe scheme as plain text rather than a link" do
      expect(helper.license_links(value: ["javascript:alert(1)"]))
        .not_to include("href=")
    end

    it "renders an off-authority URI value as a link with the value as its own label" do
      expect(helper.license_links(value: ["http://example.com/unknown"]))
        .to eq("<a href=\"http://example.com/unknown\">http://example.com/unknown</a>")
    end

    it "escapes HTML in an off-authority free-text value" do
      output = helper.license_links(value: ["<script>alert(1)</script>"])
      expect(output).not_to include("<script>")
      expect(output).to include("&lt;script&gt;")
    end
  end

  describe "#rights_statment_links" do
    it "maps the url to a link with a label" do
      expect(helper.rights_statement_links(
               value: ["http://rightsstatements.org/vocab/InC/1.0/"]
             )).to eq("<a href=\"http://rightsstatements.org/vocab/InC/1.0/\">In Copyright</a>")
    end

    it "renders an off-authority free-text value as plain text" do
      expect(helper.rights_statement_links(value: ["All rights reserved"]))
        .to eq("All rights reserved")
    end

    it "renders a non-URI single token as plain text rather than a relative link" do
      expect(helper.rights_statement_links(value: ["moomin"])).to eq("moomin")
    end

    it "renders a value with an unsafe scheme as plain text rather than a link" do
      expect(helper.rights_statement_links(value: ["javascript:alert(1)"]))
        .not_to include("href=")
    end

    it "renders an off-authority URI value as a link with the value as its own label" do
      expect(helper.rights_statement_links(value: ["http://example.com/unknown"]))
        .to eq("<a href=\"http://example.com/unknown\">http://example.com/unknown</a>")
    end

    it "escapes HTML in an off-authority free-text value" do
      output = helper.rights_statement_links(value: ["<script>alert(1)</script>"])
      expect(output).not_to include("<script>")
      expect(output).to include("&lt;script&gt;")
    end
  end

  describe "#human_readable_date" do
    it "ensures that the display of the date is human-readable" do
      expect(helper.human_readable_date(value: ["2016-08-15T00:00:00Z"])).to eq("08/15/2016")
    end
  end

  describe "#banner_image" do
    it "returns the configured Hyrax banner image" do
      expect(helper.banner_image).to eq(Hyrax.config.banner_image)
    end
  end

  describe "#collection_title_by_id" do
    let(:solr_doc) { double(id: "abcd12345") }
    let(:bad_solr_doc) { double(id: "efgh67890") }
    let(:solr_response) { double(docs: [solr_doc]) }
    let(:bad_solr_response) { double(docs: [bad_solr_doc]) }
    let(:empty_solr_response) { double(docs: []) }
    let(:repository) { double }

    before do
      allow(controller).to receive(:blacklight_config).and_return(CatalogController.blacklight_config)
      allow(controller.blacklight_config).to receive(:repository).and_return(repository)
      allow(solr_doc).to receive(:[]).with("title_tesim").and_return(["Collection of Awesomeness"])
      allow(bad_solr_doc).to receive(:[]).with("title_tesim").and_return(nil)
      allow(repository).to receive(:find).with("abcd12345").and_return(solr_response)
      allow(repository).to receive(:find).with("efgh67890").and_return(bad_solr_response)
      allow(repository).to receive(:find).with("bad-id").and_return(empty_solr_response)
      allow(repository).to receive(:find).with("error-id").and_raise(Blacklight::Exceptions::RecordNotFound)
    end

    it "returns the first title of the collection" do
      expect(helper.collection_title_by_id("abcd12345")).to eq "Collection of Awesomeness"
    end

    it "returns nil if collection doesn't have title_tesim field" do
      expect(helper.collection_title_by_id("efgh67890")).to eq nil
    end

    it "returns nil if collection not found" do
      expect(helper.collection_title_by_id("bad-id")).to eq nil
    end

    it "returns nil if RecordNotFound is raised" do
      expect(helper.collection_title_by_id("error-id")).to eq nil
    end
  end

  describe "#thumbnail_label_for" do
    it "gives a string even if no thumbnail label can be found" do
      expect(helper.thumbnail_label_for(object: Object.new)).to be_a String
    end

    it 'interoperates with display objects with #thumbnail_title' do
      model_or_presenter_or_form = double(thumbnail_title: 'my display thumbnail title')

      expect(helper.thumbnail_label_for(object: model_or_presenter_or_form))
        .to eq 'my display thumbnail title'
    end

    it 'interoperates with CollectionForm', :active_fedora do
      collection = ::Collection.new
      collection.thumbnail = ::FileSet.create(title: ["thumbnail"])

      form = Hyrax::Forms::CollectionForm.new(collection,
                                              :FAKE_ABILITY,
                                              :FAKE_BLACKLIGHT_REPOSITORY)

      expect(helper.thumbnail_label_for(object: form)).to eq 'thumbnail'
    end

    it 'interoperates with AdminSetForm', :active_fedora do
      admin_set = AdminSet.new
      admin_set.thumbnail = ::FileSet.create(title: ["thumbnail"])

      form = Hyrax::Forms::AdminSetForm.new(admin_set,
                                            :FAKE_ABILITY,
                                            :FAKE_BLACKLIGHT_REPOSITORY)

      expect(helper.thumbnail_label_for(object: form)).to eq 'thumbnail'
    end
  end

  describe "#cast_to_date_time_format" do
    it "casts well date-like strings to the specified format" do
      expect(helper.cast_to_date_time_format("2022-08-29 09:41:00 -0400", format: "%Y-%m-%d")).to eq("2022-08-29")
    end

    it "casts well date-like strings to the specified format" do
      now = Time.zone.now
      expect(helper.cast_to_date_time_format(now, format: "%Y-%m-%d")).to eq(now.strftime("%Y-%m-%d"))
    end

    it "falls back to the given string" do
      expect(helper.cast_to_date_time_format("Hyrax Life", format: "%Y-%m-%d")).to eq("Hyrax Life")
    end

    it "casts nil to empty string" do
      expect(helper.cast_to_date_time_format(nil, format: "%Y-%m-%d")).to eq("")
    end
  end
end
