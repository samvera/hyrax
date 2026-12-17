# frozen_string_literal: true

RSpec.describe Hyrax::IiifCollectionManifestPresenter do
  subject(:presenter) { described_class.new(collection_doc) }
  let(:hostname) { 'http://example.com' }
  let(:collection_doc) do
    SolrDocument.new(id: 'coll1', has_model_ssim: [Hyrax.config.collection_model], title_tesim: ['Maps'])
  end
  let(:work_doc) do
    SolrDocument.new(id: 'work1', has_model_ssim: ['Monograph'], title_tesim: ['A map'])
  end
  let(:subcollection_doc) do
    SolrDocument.new(id: 'coll2', has_model_ssim: [Hyrax.config.collection_model], title_tesim: ['Old maps'])
  end

  before { presenter.hostname = hostname }

  describe '#manifest_url' do
    it 'is the collection manifest route' do
      expect(presenter.manifest_url).to eq 'http://example.com/collections/coll1/manifest'
    end
  end

  describe '#homepage' do
    it 'links to the collection page' do
      expect(presenter.homepage.first)
        .to include('id' => 'http://example.com/collections/coll1', 'type' => 'Text', 'label' => { 'none' => ['Maps'] })
    end
  end

  describe '#file_set_presenters' do
    it { expect(presenter.file_set_presenters).to be_empty }
  end

  describe '#work_presenters' do
    let(:ability) { instance_double(Ability) }

    before do
      presenter.ability = ability
      presenter.member_docs = [work_doc, subcollection_doc]
    end

    it 'presents subcollections as collections and works as members' do
      expect(presenter.work_presenters.map(&:class))
        .to eq [described_class::MemberPresenter, described_class]
    end

    it 'passes on the hostname and ability' do
      expect(presenter.work_presenters).to all(have_attributes(hostname: hostname, ability: ability))
    end

    it 'lists members without loading their files' do
      expect(presenter.work_presenters.first.member_presenters).to be_empty
    end

    context 'without members' do
      before { presenter.member_docs = nil }

      it { expect(presenter.work_presenters).to be_empty }
    end
  end
end
