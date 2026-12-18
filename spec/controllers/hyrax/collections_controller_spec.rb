# frozen_string_literal: true
RSpec.describe Hyrax::CollectionsController, clean_repo: true do
  routes { Hyrax::Engine.routes }
  let(:user)  { create(:user) }
  let(:other) { build(:user) }

  let(:collection) do
    FactoryBot.valkyrie_create(:hyrax_collection,
                               :public,
                               title: ["My collection"],
                               edit_users: [user.user_key], read_users: [user.user_key])
  end

  let(:asset1)        { FactoryBot.valkyrie_create(:monograph, title: ["First of the Assets"], edit_users: [user.user_key], read_users: [user.user_key]) }
  let(:asset2)        { FactoryBot.valkyrie_create(:monograph, title: ["Second of the Assets"], edit_users: [user.user_key], read_users: [user.user_key]) }
  let(:asset3)        { FactoryBot.valkyrie_create(:monograph, title: ["Third of the Assets"], edit_users: [user.user_key], read_users: [user.user_key]) }
  let(:asset4)        { FactoryBot.valkyrie_create(:hyrax_collection, title: ["First subcollection"], edit_users: [user.user_key], read_users: [user.user_key]) }
  let(:asset5)        { FactoryBot.valkyrie_create(:hyrax_collection, title: ["Second subcollection"], edit_users: [user.user_key], read_users: [user.user_key]) }
  let(:unowned_asset) { FactoryBot.valkyrie_create(:work, user: other) }

  let(:collection_attrs) do
    { title: ['My First Collection'] }
  end

  describe "#show" do # public landing page
    context "when signed in" do
      before do
        sign_in user
        if collection.is_a? Valkyrie::Resource
          Hyrax::Collections::CollectionMemberService.add_members(collection_id: collection.id,
                                                                  new_members: [asset1, asset2, asset3, asset4, asset5],
                                                                  user: user)
        else
          [asset1, asset2, asset3, asset4, asset5].each do |asset|
            asset.member_of_collections = [collection]
            asset.save
          end
        end
      end

      it "returns the collection and its members" do # rubocop:disable RSpec/ExampleLength
        expect(controller).to receive(:add_breadcrumb).with('Home', Hyrax::Engine.routes.url_helpers.root_path)
        expect(controller).to receive(:add_breadcrumb).with('Dashboard', Hyrax::Engine.routes.url_helpers.dashboard_path)
        expect(controller).to receive(:add_breadcrumb).with('Collections', Hyrax::Engine.routes.url_helpers.my_collections_path)
        expect(controller).to receive(:add_breadcrumb).with('My collection', collection_path(collection.id), { "aria-current" => "page" })
        get :show, params: { id: collection }
        expect(response).to be_successful
        expect(response).to render_template("layouts/hyrax/1_column")
        expect(assigns[:presenter]).to be_kind_of Hyrax::CollectionPresenter
        expect(assigns[:presenter].title).to match_array collection.title
        expect(assigns[:member_docs].map(&:id)).to match_array [asset1, asset2, asset3].map(&:id)
        expect(assigns[:subcollection_docs].map(&:id)).to match_array [asset4, asset5].map(&:id)
        expect(assigns[:members_count]).to eq(3)
        expect(assigns[:subcollection_count]).to eq(2)
      end

      context "with the gallery view" do
        render_views

        context "when bookmarks are off" do
          before { allow(Flipflop).to receive(:bookmarks?).and_return(false) }

          it "leaves the bookmark control off each work" do
            get :show, params: { id: collection, view: 'gallery' }

            expect(response.body).to include('documents-gallery')
            expect(response.body).not_to include('bookmark-toggle')
          end
        end

        context "when bookmarks are on" do
          before { allow(Flipflop).to receive(:bookmarks?).and_return(true) }

          it "puts a bookmark control on each work" do
            get :show, params: { id: collection, view: 'gallery' }

            expect(response.body).to include('bookmark-toggle')
          end
        end
      end

      context "and searching" do
        it "returns some works and subcollections" do
          # "/collections/4m90dv529?utf8=%E2%9C%93&cq=King+Louie&sort="
          get :show, params: { id: collection, cq: "Second" }
          expect(assigns[:presenter]).to be_kind_of Hyrax::CollectionPresenter
          expect(assigns[:member_docs].map(&:id)).to match_array [asset2].map(&:id)
          expect(assigns[:subcollection_docs].map(&:id)).to match_array [asset5].map(&:id)
          expect(assigns[:members_count]).to eq(1)
          expect(assigns[:subcollection_count]).to eq(1)
        end
      end

      context 'when the page parameter is passed' do
        it 'loads the collection (paying no attention to the page param)' do
          get :show, params: { id: collection, page: '2' }
          expect(response).to be_successful
          expect(assigns[:presenter]).to be_kind_of Hyrax::CollectionPresenter
          expect(assigns[:presenter].to_s).to eq 'My collection'
        end
      end

      context "without a referer" do
        it "sets breadcrumbs" do
          expect(controller).to receive(:add_breadcrumb).with('Home', Hyrax::Engine.routes.url_helpers.root_path)
          expect(controller).to receive(:add_breadcrumb).with('Dashboard', Hyrax::Engine.routes.url_helpers.dashboard_path)
          expect(controller).to receive(:add_breadcrumb).with('Collections', Hyrax::Engine.routes.url_helpers.my_collections_path)
          expect(controller).to receive(:add_breadcrumb).with('My collection', collection_path(collection.id), { "aria-current" => "page" })
          get :show, params: { id: collection }
          expect(response).to be_successful
        end
      end

      context "with a referer" do
        before do
          request.env['HTTP_REFERER'] = 'http://test.host/foo'
        end

        it "sets breadcrumbs" do
          expect(controller).to receive(:add_breadcrumb).with('Home', Hyrax::Engine.routes.url_helpers.root_path)
          expect(controller).to receive(:add_breadcrumb).with('Dashboard', Hyrax::Engine.routes.url_helpers.dashboard_path)
          expect(controller).to receive(:add_breadcrumb).with('Collections', Hyrax::Engine.routes.url_helpers.my_collections_path)
          expect(controller).to receive(:add_breadcrumb).with('My collection', collection_path(collection.id), { "aria-current" => "page" })
          get :show, params: { id: collection }
          expect(response).to be_successful
        end
      end
    end

    context "not signed in" do
      it "does not show me files in the collection" do
        get :show, params: { id: collection }
        expect(assigns[:member_docs].count).to eq 0
        expect(assigns[:subcollection_docs].count).to eq 0
      end
    end

    context "without a referer" do
      it "sets breadcrumbs" do
        expect(controller).not_to receive(:add_breadcrumb).with(I18n.t('hyrax.dashboard.title'), Hyrax::Engine.routes.url_helpers.dashboard_path)
        expect(controller).not_to receive(:add_breadcrumb).with('Your Collections', Hyrax::Engine.routes.url_helpers.my_collections_path)
        expect(controller).not_to receive(:add_breadcrumb).with('My collection', collection_path(collection.id))

        get :show, params: { id: collection }
        expect(response).to be_successful
      end
    end

    context "with a referer" do
      before do
        request.env['HTTP_REFERER'] = 'http://test.host/foo'
      end

      it "sets breadcrumbs" do
        expect(controller).not_to receive(:add_breadcrumb).with(I18n.t('hyrax.dashboard.title'), Hyrax::Engine.routes.url_helpers.dashboard_path)
        expect(controller).not_to receive(:add_breadcrumb).with('Your Collections', Hyrax::Engine.routes.url_helpers.my_collections_path)
        expect(controller).to receive(:add_breadcrumb).with('My collection', collection_path(collection.id), { "aria-current" => "page" })
        get :show, params: { id: collection }
        expect(response).to be_successful
      end
    end
  end

  describe "#manifest" do
    let(:manifest) { JSON.parse(response.body) }
    let(:factory) { IIIFManifest::ManifestFactory }
    let(:member_ids) do
      manifest.values_at('items', 'manifests', 'collections').flatten.compact.map { |member| member['id'] || member['@id'] }
    end

    before do
      allow(Hyrax.config).to receive(:iiif_manifest_factory).and_return(factory)
      Hyrax::Collections::CollectionMemberService.add_members(collection_id: collection.id,
                                                              new_members: [asset1, asset4],
                                                              user: user)
    end

    context "when signed in" do
      before { sign_in user }

      context "with v2" do
        let(:factory) { IIIFManifest::ManifestFactory }

        it "lists works under manifests and subcollections under collections" do
          get :manifest, params: { id: collection, format: :json }

          expect(response).to be_successful
          expect(response.headers['Access-Control-Allow-Origin']).to eq '*'
          expect(manifest).to include('@type' => 'sc:Collection', 'label' => 'My collection')
          expect(manifest['manifests'].map { |member| member['@id'] }).to contain_exactly(a_string_including(asset1.id.to_s))
          expect(manifest['collections'].map { |member| member['@id'] }).to contain_exactly(a_string_including(asset4.id.to_s))
        end
      end

      context "with v3" do
        let(:factory) { IIIFManifest::V3::ManifestFactory }

        it "lists works as manifests and subcollections as collections under items" do
          get :manifest, params: { id: collection, format: :json }

          expect(response).to be_successful
          expect(response.headers['Access-Control-Allow-Origin']).to eq '*'
          expect(manifest).to include('type' => 'Collection', 'label' => { 'none' => ['My collection'] })
          expect(manifest['items'].map { |member| [member['type'], member['id']] })
            .to contain_exactly(['Manifest', a_string_including(asset1.id.to_s)], ['Collection', a_string_including(asset4.id.to_s)])
        end
      end

      context "with more members than one Solr request returns" do
        before { allow(Hyrax.config).to receive(:solr_rows_per_request).and_return(1) }

        it "pages through all of them" do
          get :manifest, params: { id: collection, format: :json }

          expect(member_ids).to contain_exactly(a_string_including(asset1.id.to_s), a_string_including(asset4.id.to_s))
        end
      end
    end

    context "not signed in" do
      let(:public_work) { FactoryBot.valkyrie_create(:monograph, :public, title: ["Public asset"]) }

      before do
        Hyrax::Collections::CollectionMemberService.add_members(collection_id: collection.id,
                                                                new_members: [public_work],
                                                                user: user)
      end

      it "lists only the public members" do
        get :manifest, params: { id: collection, format: :json }

        expect(response).to be_successful
        expect(member_ids).to contain_exactly(a_string_including(public_work.id.to_s))
      end
    end

    context "with a collection the user cannot see" do
      let(:collection) { FactoryBot.valkyrie_create(:hyrax_collection, title: ["Private collection"]) }

      it "denies access" do
        get :manifest, params: { id: collection, format: :json }

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end
end
