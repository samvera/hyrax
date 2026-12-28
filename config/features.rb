# frozen_string_literal: true
Flipflop.configure do
  # Strategies will be used in the order listed here.
  strategy :cookie
  strategy :active_record, class: Hyrax::Feature
  strategy Hyrax::Strategies::YamlStrategy, config: Hyrax.config.feature_config_path
  strategy :default

  group :site_configuration do
    feature :bookmarks,
            default: false,
            description: "Let users bookmark items from search results and collection galleries."

    feature :cache_work_iiif_manifest,
            default: false,
            description: "Use Rails.cache to cache the JSON document for IIIF manifests"

    feature :iiif_av,
            title: "IIIF A/V Support",
            default: false,
            description: "Enable support for A/V content in IIIF v3 manifests."

    feature :iiif_pdf,
            title: "IIIF PDF Support",
            default: false,
            description: "Enable support for PDF content in IIIF v3 manifests."

    feature :hide_private_items,
            default: false,
            description: "Do not show the private items."

    feature :hide_social_buttons,
            default: false,
            description: "Do not show social media share buttons."

    feature :hide_users_list,
            default: true,
            description: "Do not show users list unless user has authenticated."

    feature :read_only,
            default: false,
            description: "Put the system into read-only mode. Deposits, edits, approvals and anything that makes a change to the data will be disabled."

    feature :validate_local_controlled_vocabulary,
            default: false,
            description: "Validate local controlled vocabulary."
  end

  group :repository_management do
    feature :active_deposit_agreement_acceptance,
            default: Hyrax.config.active_deposit_agreement_acceptance?,
            description: "Require an active acceptance of the deposit agreement by checking a checkbox"

    # Note, if this is deactivated, a default admin set will be created and all
    # works will be assigned to it when they are created.
    feature :assign_admin_set,
            default: true,
            description: "Ability to assign uploaded items to an admin set"

    feature :batch_upload,
            default: false,
            description: "Enable uploading batches of works"

    feature :proxy_deposit,
            default: true,
            description: "Depositors may designate proxies to deposit works on their behalf"

    feature :show_deposit_agreement,
            default: true,
            description: "Show a deposit agreement to users creating works"

    feature :transfer_works,
            default: true,
            description: "Depositors may transfer their works to another user"
  end

  group :experimental_features do
    # See documentation/redirects.md for the redirects feature.
    if Hyrax.config.redirects_enabled?
      feature :redirects,
              default: false,
              description: "Enable per-record URL redirects from legacy paths to the canonical Hyku URL."
    end

    # See documentation/flexible_metadata.md.
    feature :separate_profile_views,
            default: false,
            description: "With flexible metadata, let the m3 profile's view options control each page separately: a property gets a " \
                         "search-results column only when it declares view options (view: { search_results: true } is enough), " \
                         "options for search results do not put a property on a work page or in a collection page's list of profile properties, " \
                         "and columns the CatalogController declares still show."

    feature :copy_permalink_button,
            default: false,
            description: "Show a 'Copy permalink' button on work and collection show pages that copies the record's canonical UUID-based URL to the clipboard."
  end

rescue Flipflop::StrategyError, Flipflop::FeatureError => err
  Hyrax.logger.warn "Ignoring #{err}: #{err.message}"
end
