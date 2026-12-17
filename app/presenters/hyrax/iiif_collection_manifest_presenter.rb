# frozen_string_literal: true

module Hyrax
  ##
  # Wraps a collection in the interface +IIIFManifest+ needs to build a IIIF
  # Collection: its works and subcollections become the collection's items.
  #
  # Members are given as Solr documents from a single query, so building the
  # collection costs one search however many members it has.
  class IiifCollectionManifestPresenter < IiifManifestPresenter
    ##
    # @!attribute [w] member_docs
    #   @return [Array<SolrDocument>]
    attr_writer :member_docs

    ##
    # @return [String]
    def manifest_url
      Hyrax::Engine.routes.url_helpers.manifest_collection_url(id, host: hostname)
    end

    ##
    # @return [Array<Hash{String => String}>]
    def homepage
      [{
        'id' => Hyrax::Engine.routes.url_helpers.collection_url(id, host: hostname),
        'type' => 'Text',
        'format' => 'text/html',
        'label' => { 'none' => [Array(title).first || ''] }
      }]
    end

    ##
    # A collection has no canvases; skips the member lookup the parent would do.
    #
    # @return [Array]
    def file_set_presenters
      []
    end

    ##
    # @return [Array<IiifManifestPresenter>]
    def work_presenters
      @work_presenters ||= Array(@member_docs).map do |doc|
        klass = doc.collection? ? IiifCollectionManifestPresenter : MemberPresenter
        klass.new(doc).tap do |presenter|
          presenter.hostname = hostname
          presenter.ability  = ability
        end
      end
    end

    ##
    # A work listed in a collection: label, metadata and a link to its own
    # manifest, without loading its files.
    class MemberPresenter < IiifManifestPresenter
      def member_presenters
        []
      end
    end
  end
end
