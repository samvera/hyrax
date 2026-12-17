# frozen_string_literal: true
module Hyrax
  class CollectionsController < ApplicationController
    include CollectionsControllerBehavior
    include BreadcrumbsForCollections
    with_themed_layout :decide_layout
    load_and_authorize_resource except: [:index, :manifest],
                                instance_name: :collection,
                                class: Hyrax.config.collection_model

    skip_load_resource only: :create if
      Hyrax.config.collection_class < ActiveFedora::Base

    # Renders a JSON response with a list of files in this collection
    # This is used by the edit form to populate the thumbnail_id dropdown
    def files
      result = form.select_files.map do |label, id|
        { id: id, text: label }
      end
      render json: result
    end

    def manifest
      locale = params[:locale] || current_user&.preferred_locale || I18n.default_locale
      I18n.with_locale(locale) do
        headers['Access-Control-Allow-Origin'] = '*'
        render json: Hyrax::ManifestBuilderService.manifest_for(presenter: iiif_manifest_presenter)
      end
    end

    private

    def iiif_manifest_presenter
      collection_doc = curation_concern
      IiifCollectionManifestPresenter.new(collection_doc).tap do |presenter|
        presenter.hostname = request.base_url.force_encoding('UTF-8')
        presenter.ability = current_ability
        presenter.member_docs = manifest_member_docs(collection_doc)
      end
    end

    def manifest_member_docs(collection_doc)
      builder = Hyrax::CollectionMemberSearchBuilder.new(self, collection: collection_doc, search_includes_models: :all)
      Hyrax::SolrService.fetch_all do |rows, start|
        blacklight_config.repository.search(builder.query.merge(rows: rows, start: start))
      end
    end

    def form
      @form ||= form_class.new(@collection, current_ability, repository)
    end

    def decide_layout
      layout = case action_name
               when 'show'
                 '1_column'
               else
                 'dashboard'
               end
      File.join(theme, layout)
    end
  end
end
