# Flexible Metadata

Hyrax v5.3 and later includes flexible metadata functionality that allows administrators to configure metadata schemas through the UI using M3 (Machine-readable Metadata Modeling) profiles. This feature is **disabled by default** and must be explicitly enabled.

### Key Features

- **UI-based Configuration**: Admins can define and manage metadata fields through the Hyku admin dashboard
- **Multi-tenant Support**: Full support for Hyku's multi-tenant architecture
- **Version Control**: Metadata profiles can be versioned, imported, and exported
- **Work Type Customization**: Control over field labels, required status, searchability, and more per Work Type
- **Reduced Developer Dependency**: Basic metadata changes no longer require developer involvement

## Configuration

Setting the Hyrax configuration option `flexible` will allow the M3 profile loader and other flexible metadata elements to appear in the UI. It does not make any of the models themselves use flexible metadata.

There are two ways to make models flexible:

- Setting the Hyrax configuration option `flexible_classes` will toggle flexible metadata on for those classes automatically in Hyrax.
- Manually adding `acts_as_flexible` to any model class that inherits from `Hyrax::Resource`

You may choose whether to include the basic metadata always or to make them part of the flexible metadata profile. If you wish to use the default provided M3 profile, you must set `admin_set_include_metadata`, `collection_include_metadata`, `file_set_include_metadata`, or `work_include_metadata` to `false` so that basic metadata can instead be read from the flexible metadata profile. You can also set all of these from the ENV by setting the `HYRAX_DISABLE_INCLUDE_METADATA` environment variable to `true`.


### Koppie Flexible
HYRAX_FLEXIBLE=true
HYRAX_FLEXIBLE_CLASSES=Hyrax::AdministrativeSet,CollectionResource,FileSet,GenericWork,Monograph
HYRAX_DISABLE_INCLUDE_METADATA=true

### Dassie Flexible
export HYRAX_FLEXIBLE=true
export HYRAX_FLEXIBLE_CLASSES=AdminSetResource,CollectionResource,Hyrax::FileSet,GenericWorkResource,Monograph
export HYRAX_DISABLE_INCLUDE_METADATA=true
export VALKYRIE_TRANSITION=true # this is needed to properly load Valkyrie models in Hyrax config and Bulkrax

## Documentation

For comprehensive information about flexible metadata, including:

- How to create and manage metadata profiles
- M3 profile structure and syntax
- Work Type configuration
- Schema versioning
- User guide for administrators

See the official [Flexible Metadata Documentation](https://samvera.atlassian.net/wiki/spaces/hyraxdocs/pages/3382542341/Flexible+Metadata) on the Samvera Confluence.

## Property visibility flags

A property declaration can mark a field as restricted so it is hidden from public visitors. Two flags are supported, each enforcing an independent restriction:

- **`admin_only`** — the field renders on show pages only when the current user is an admin by `Hyrax::Ability#admin?`, which by default means membership in the admin group.
- **`editor_only`** — the field renders on show pages only when the current user has CanCan `:edit` ability on the record being viewed. Admins satisfy this by virtue of edit permission on everything, so an `editor_only` field is visible to admins as well as to per-record editors.

Each flag is an independent restrictor. When both are set on the same field, both must pass: the field renders only for users who are admin *and* an editor of the record.

### Catalog behavior

Restricted fields (declared with either `admin_only` or `editor_only`) are **not exposed through the Blacklight catalog at all** — no search-results column, no facet, and not added to free-text search. Hiding occurs at field registration time, not at render time, so a restricted field's data does not appear in catalog responses for any user.

Visibility for restricted fields is enforced on show pages by the `field_visible?` view helper.

### Work JSON

A work's JSON (`/concern/<type>/:id.json`) leaves out the fields that `admin_only` and `editor_only` hide from the current user, by the same rule as the show page. A work keeps the attributes of the profile version it was saved under, so a field is left out when either that version or the current one restricts it. The JSON reads a nested `view: { admin_only: true }` as a restriction too. With flexible metadata on, the show page reads only the top-level and `indexing` flags, so there the JSON can be stricter than the page.

### `view:`-driven visibility (show page and catalog separately)

Beyond the role flags, a property's `view:` block controls show-page and catalog visibility independently:

- **Show page is opt-in via `view:`.** A property renders on the show page only when it declares a meaningful `view:` block (e.g. `html_dl: true`); a property with no `view:` block is not enrolled in show-page rendering at all (the `display_label` / `admin_only` / `editor_only` / `collection_page` keys alone don't count). Within a rendered field, `view: { show_page: false }` hides it from the show page for everyone (the value is still stored and indexed).
- **`view: { collection_page: false }`** keeps the property off collection pages. Alongside a view option that puts it on the show page, such as `html_dl: true`, the property stays on work and file set show pages. See [Collection page fields](#collection-page-fields).
- **Search-results columns** are shown for every stored-searchable property unless it sets **`view: { search_results: false }`**, which drops the column while leaving the property on the show page. A property without a column still stays in keyword search and can still be **facetable** (declare `facetable` in `indexing:`). A column the application's `CatalogController` declares itself takes the profile's label and rendering; `search_results: false` leaves it as the `CatalogController` declares it, and the column still shows.

These combine with the role flags: `admin_only` / `editor_only` remove a property from the catalog entirely (column, facet *and* keyword search) at registration time, whereas `search_results: false` removes only the column.

#### Separate profile views

The `separate_profile_views` feature, off by default, makes search-results columns opt-in the way the show page is: the profile adds a column for a stored-searchable property only when it declares view options, and `view: { search_results: true }` on its own is enough. A column the application's `CatalogController` declares still shows, with the profile's label and rendering. The search-results options `search_results` and `search_results_truncate` also stop counting toward work pages and toward the collection page lists that read view options, an app's `collection_terms` and `dynamic: true` (see [Collection page fields](#collection-page-fields)). So `view: { search_results: true }` gives a property a column without putting it on those pages, and `view: { search_results: false }` on its own keeps it off those pages and adds no column. An admin turns it on under Features, and it takes effect on the next page load, so give the profile's properties the `view:` options they need before turning it on.

### Declaring the flags

In a YAML schema (HYRAX_FLEXIBLE=false), declare the flag at the top level of the property:

```yaml
admin_note:
  type: string
  multiple: false
  predicate: http://schema.org/positiveNotes
  editor_only: true
  view:
    html_dl: true
```

In an m3 profile (HYRAX_FLEXIBLE=true), declare the flag as a string entry in the property's `indexing:` array, alongside index keys and the standard `stored_searchable` / `facetable` flags:

```yaml
admin_note:
  available_on:
    class:
      - GenericWork
  display_label:
    default: Admin Note
  indexing:
    - admin_note_tesim
    - stored_searchable
    - editor_only
  property_uri: http://schema.org/positiveNotes
  range: http://www.w3.org/2001/XMLSchema#string
```

Use `admin_only` in place of `editor_only` to restrict visibility to admins only.

## Controlled-vocabulary labels

A controlled vocabulary term has two parts: an **id** — the value works store — and a **label**. Where the two differ, an id alone reads as opaque: a term whose id is `local_auth_123` and whose label is "Opaque Term" would otherwise display as `local_auth_123` on work pages, in search results, and in facets.

A property is treated as controlled when its `controlled_values.sources` names an authority (anything other than the `"null"` free-text sentinel), the configured label service can resolve that authority, and its `indexing:` array names the Solr fields the labels ride beside.

The `indexing:` array must name the Solr fields themselves. `stored_searchable` and `facetable` are directives that carry no field name, and a property declaring only those has no index keys for the indexer to write label companions beside — such a property is left exactly as it is today.

```yaml
resource_type:
  controlled_values:
    format: http://www.w3.org/2001/XMLSchema#string
    sources:
      - resource_types
  indexing:
    - resource_type_tesim   # required for labels in rows, on show pages and in keyword search
    - resource_type_sim     # required for the label facet
    - facetable
```

Given that, Hyrax:

- **indexes** the labels beside the stored ids, as `<index_key>_label` — `resource_type_tesim` gains `resource_type_label_tesim`. The ids are left in place: they are the link target for a URI-valued authority and what OAI harvests. Labels are positionally parallel to the values, repeating the id where a term does not resolve.
- **renders** the label on the show page, linking it to the id where the id is an `http`/`https` URI.
- **facets and links** on `<property>_label_sim`, and shows the label in the search-result row, falling back to the id for works indexed before the label fields existed. The id facet stays configured alongside the label facet — hidden from the sidebar, so the ids are not listed beside the labels, but still resolving `f[<property>_sim][]` from saved searches and bookmarks.

Reindex after registering a service. Until then the label fields are empty: search-result rows fall back to showing the id, while the row's facet link points at the label facet, so clicking a value returns nothing. Both agree once the corpus is reindexed.

Because this is driven by the profile, a property or vocabulary added to an m3 profile is covered with no `CatalogController` change.

### Registering a label service

Hyrax has no vocabulary store of its own, so resolution is injectable. The default resolves nothing, which leaves indexing and rendering byte-identical to an installation without this feature.

Hyrax ships a resolver backed by the local [Questioning Authority](https://github.com/samvera/questioning_authority) vocabularies in `config/authorities/`. It is **not** installed by default; register it to turn the feature on:

```ruby
# config/initializers/hyrax.rb
Hyrax.config.controlled_vocabulary_label_service = Hyrax::QaControlledVocabularyLabelService.new
```

A property's `controlled_values.sources` entry is matched to a local subauthority of the same name, so a property citing `licenses` resolves against `config/authorities/licenses.yml`. Remote authorities (Geonames, LOC) are never resolved — doing so would mean a network request per value during indexing.

**Reindex after registering.** The show page and catalog read the label fields the indexer writes, so an existing corpus keeps displaying ids until it has been reindexed.

An application with its own vocabulary store registers its own resolver instead:

```ruby
Hyrax.config.controlled_vocabulary_label_service = MyLabelService.new
```

A service need only implement the two methods on `Hyrax::ControlledVocabularyLabelService`:

| method | returns |
| --- | --- |
| `resolvable?(source)` | whether labels can be resolved for the named vocabulary |
| `labels_for(source, values)` | one label per value, in order, the id where unresolved |

`labels_for` must stay positional — the renderer pairs values to labels, so an unresolved value has to hold its place. `resolvable?` should answer `false` for remote authorities: resolving one means a network call per value, which has no place in an indexing run.

## Collection page fields

Collection pages, public and dashboard, list `Hyrax::CollectionPresenter.terms` followed by the collection's inline compound fields, as they always have: the presenter's `terms_with_values`, in that order, with Hyrax's labels and rendering. An app can still change the list by overriding `CollectionPresenter.terms`. Both pages list `collection_terms_with_values(presenter)` from `Hyrax::CollectionsHelper`, which skips fields with no value; `collection_terms_for(presenter)` returns the same list before that step.

The description is not in `CollectionPresenter.terms`: collection and admin set pages show it in its own block above the rows (`hyrax/collections/_collection_description`), so listing `:description` in `collection_terms`, or giving it a `view:` block when asking for the profile's properties (`dynamic: true`), shows it twice.

For a collection saved under the m3 profile, this list leaves out:

- properties marked `view: { collection_page: false }`, so a compound field, which is appended to the list, can be kept off collection pages (admin set pages included);
- properties the profile restricts with `admin_only` or `editor_only` in `indexing:`, from viewers who are not admins or editors of the collection.

A term on this list shows whether or not its property has a `view:` block.

Card compounds (`view: { display: card }`) render as their own cards below the rows on every collection page; `collection_page: false` and the `admin_only` and `editor_only` flags do not apply to them.

### An app's own list

`config.collection_terms = %i[abstract creator subject]` in a `Hyrax.config` block replaces the list on every collection page with those fields, in that order. Admin set pages keep their own terms. A listed field shows only if the collection presenter reads it from the collection's Solr document, its profile or its compound fields, as a work presenter does (`total_items` always can). So a presenter-only method such as `total_viewable_items` is skipped, and a field the Solr document reads, such as `abstract` on a collection saved without the profile, is shown. For a collection saved under the m3 profile, a listed field:

- shows only if its property has a `view:` block (with the `separate_profile_views` feature on, search-results options alone don't count; see [Separate profile views](#separate-profile-views));
- is left out if it is a card compound, or is marked `collection_page: false` or `show_page: false`;
- is left out for viewers its `admin_only` or `editor_only` indexing flag excludes;
- takes its label and rendering (`render_as`) from the profile.

### The profile's properties (`dynamic: true`)

A page can list the profile's own properties instead of `CollectionPresenter.terms` by rendering either partial with `dynamic: true`:

```erb
<%= render 'hyrax/collections/show_descriptions', dynamic: true %>
```

The rows then start with the summary rows the presenter computes, Total items (and Contexts on a flexible admin set), as far as the presenter's `terms` includes them. The deprecated Size row, which always reads "unknown", is not among the default terms; an app that adds `:size` back to `CollectionPresenter.terms` still gets it as a summary row. Every property the profile gives a `view:` block for the collection's class follows (with the `separate_profile_views` feature on, not one with only search-results options), in profile order, under the same rules as an app's list, including the profile's labels and rendering. Without the partial, call `collection_terms_with_values(presenter, dynamic: true)`, or `collection_terms_for(presenter, dynamic: true)` for the list before empty fields are skipped, and pass `dynamic: true` to `collection_metadata_label` and `collection_metadata_value` to get the profile's labels and rendering. Hyrax's own pages do not set this option, and an app's list, when set, takes precedence over it.

`collection_terms_with_values` skips fields with no value in every case. A flexible collection's presenter reads each profile property by its `name`, as work and file set presenters do, so a property declared under another key, such as `rights_statement_optional` with `name: rights_statement`, is listed as `rights_statement`. A property declared under another key overrides the property keyed by its `name`, so it must store its values where that property does, with the same `indexing:` keys (other than `facetable`, `stored_searchable`, `admin_only` and `editor_only`) and the same multiplicity. Collection and admin set pages read the profile version the collection was saved with, and only its entries available on the collection's class. A context is set on an admin set for its works, so collection and admin set pages ignore a property limited to a context.

## Linking values back into the catalog

A property's values can be rendered as links that run a new catalog query. There are three places this can happen, and a different directive governs each:

| where | what it is | governed by |
| --- | --- | --- |
| Sidebar | the facet list in "Limit your search" | `facetable` in `indexing:` |
| Search-results rows | the property's values in a result row | `facetable`, or `view: { render_as: ... }` |
| Show page | the property's values on the work page | `view: { render_as: ... }` |

So `facetable` governs the sidebar and `render_as` governs where a value is rendered — the show page and the results row alike. A property declaring only `render_as: faceted` links its values in both places without appearing in the sidebar; one declaring only `facetable` gets the sidebar facet and results links, but plain text on the show page.

A `facetable` property's sidebar facet lists `config.default_facet_limit` values (Blacklight's default is 10), then a "more" link that pages through the rest. A facet the application already declares in its `CatalogController` keeps the `limit:` declared there, and a controlled property's label facet takes the limit of its id facet.

### What each link queries

| `render_as` | link is | queries | requires in `indexing:` |
| --- | --- | --- | --- |
| `linked` | a search | `<name>_tesim` for the **displayed** value | `<name>_tesim` |
| `faceted` | a facet filter | `<name>_sim` for the **stored** value | `<name>_sim` |

A controlled property whose label facet is registered queries that instead: `<name>_label_sim` for the label, so the link lands on the same filter the sidebar offers rather than a second one the sidebar cannot match. Where no label facet exists, the link keeps using `<name>_sim` and the stored value.

Neither raises when its field is missing. The link still renders and simply returns an empty result page, so the mistake surfaces only when someone clicks it.

Both apply to the show page and the search-results row. A `faceted` property's facet is registered even when it is not `facetable`, so the link resolves into a filter; Blacklight discards an `f[...]` parameter naming a facet it has no configuration for, which would otherwise leave the link returning unfiltered results.

### `linked` is for free-text properties

`linked` places the displayed value into `q` as a quoted phrase:

    /catalog?q="Ada Lovelace"&search_field=creator

That works when the stored value and the displayed value are the same string — `creator`, `publisher`, `keyword`, `subject`, `date_created`. There is nothing to reconcile, so the search returns the records that share the value.

### Use `faceted`, not `linked`, on a controlled property

A controlled property stores a term **id** and displays that term's **label**. `linked` then searches for the label in the field holding the id, and finds nothing whenever the two differ:

| stored in `resource_type_tesim` | displayed | link searches for | result |
| --- | --- | --- | --- |
| `oer` | `OER` | `"OER"` | no matches |

It is not enough that a vocabulary's ids and labels match today. An authority edited later can introduce a mismatch, and links that relied on the coincidence break with no change to the profile.

A facet link filters on the indexed value, so it is correct either way. It is also exact-match: a search for `Health Science - Nursing` can also match `Health Science - Radiology` on the shared words, while a facet filter cannot.

A controlled property that should be filterable everywhere declares all three:

```yaml
education_level:
  indexing:
    - education_level_tesim
    - education_level_sim
    - facetable          # sidebar facet
  view:
    render_as: faceted   # values link to that facet, in results rows and on the show page
    html_dl: true
```

Dropping `facetable` leaves both sets of links intact and removes only the sidebar facet — useful for a property with too many distinct values to browse. Dropping `render_as` instead leaves the sidebar facet and turns both sets of values into plain text.

### Never declare `linked` with `facetable`

Blacklight's rendering pipeline runs `HelperMethod` before `LinkToFacet`, and a helper short-circuits the remaining steps. `render_as: linked` installs such a helper, so on a `facetable` property the facet link for results values is computed and then thrown away in favor of the search link. The sidebar facet still works; the results values quietly stop filtering.

### `external_link` and `rights_statement` are unaffected

Both resolve the label from the authority and link to the stored id, so a label differing from its id is expected rather than a defect. Neither needs a facet.

### Validation

`Hyrax::FlexibleSchemaValidators::RenderAsValidator` warns on each of these cases when a profile is saved. They are warnings, not errors — the profile is structurally valid, and only a generated link is affected.

### Changing an existing property

Adding `<name>_sim` to `indexing:` creates a new Solr field. Existing records must be reindexed before the facet is populated; until then it is empty.

Adding `render_as: faceted` to a property that already indexes `<name>_sim` needs no reindex — it links to a field that is already populated. A **controlled** property is the exception: its values link to `<name>_label_sim`, which the indexer writes only for records processed since its vocabulary became resolvable. A property whose links return nothing on every value is the sign that its corpus predates that.

## Rich-text fields

A string property can be edited with a rich-text (WYSIWYG) editor and rendered as sanitized HTML. This works in both flexible and non-flexible mode and is driven by two independent directives:

- **`form: { input_type: rich_text }`** — the edit form renders the field through `records/edit_fields/_rich_text`, which emits a `<textarea class="rich-text">` (one per value; multi-valued fields keep the standard "Add another" control). `hyrax/rich_text_editor.js` attaches a **TinyMCE** WYSIWYG editor to every `textarea.rich-text` by default (tinymce-rails ships with Hyrax) and re-binds on the `managed_field:add` event so cloned rows become editors too. The `rich-text` class is also a clean override point — an app can attach a different editor — and with no JS the field degrades to a plain textarea.
- **`view: { render_as: html }`** — the show page renders the stored markup through `Hyrax::Renderers::HtmlAttributeRenderer`, which runs Rails' `sanitize` against a fixed tag/attribute allow-list (headings, lists, links, emphasis, tables; `href`/`title`/`target`/`rel`/`start`). Unsafe markup (`<script>`, `onclick`, …) is stripped at render time. This renderer owns its output, so it is unaffected by the `treat_some_user_inputs_as_markdown` Flipflop flag or any markdown decorator.

The editor stores HTML directly, so no markdown engine is involved. Sanitization happens at render time; applications may additionally sanitize on save as defense in depth.

`rich_text` is for free-text properties only. Declaring it on a controlled-vocabulary property (one whose `controlled_values.sources` names a real authority, a built-in controlled field such as `rights_statement`/`license`/`resource_type`, or a `type: controlled` compound subproperty) replaces the controlled input with a free-text editor and stores arbitrary HTML where a controlled value is expected. Saving such a profile raises a validation warning; see `Hyrax::FlexibleSchemaValidators::RichTextValidator`.

```yaml
# HYRAX_FLEXIBLE=false (config/metadata/*.yaml)
context_narrative:
  type: string
  multiple: false
  predicate: http://purl.org/dc/terms/description
  form:
    input_type: rich_text   # WYSIWYG (TinyMCE) editor on the edit form
  view:
    render_as: html         # sanitize + render the stored markup as HTML on the show page
```

## HTML fields in catalog search results

A field declared `view: { render_as: html }` stores HTML markup. Without a render helper, Blacklight escapes the value and dumps raw tags into the search-results column. `Hyrax::HyraxHelperBehavior#render_html_index_value` instead renders a clean, truncated plain-text snippet (tags → spaces, stripped, entities decoded; default 230 characters).

In flexible mode `Hyrax::FlexibleCatalogBehavior` wires this helper automatically from `render_as: html`; in non-flexible mode declare it on the field, e.g. `config.add_index_field 'context_narrative_tesim', helper_method: :render_html_index_value`.

The snippet length is author-declarable with `view: { search_results_truncate: N }` (`false` shows the full snippet; default 230). In non-flexible mode pass it as a field option (`search_results_truncate: N`). `search_results_truncate` only applies to `render_as: html` fields; declaring it without `render_as: html` raises a validation warning (it would otherwise be a silent no-op).

```yaml
# HYRAX_FLEXIBLE=true (m3 profile)
context_narrative:
  available_on:
    class:
      - GenericWorkResource
  data_type: string
  indexing:
    - context_narrative_tesim
  property_uri: http://purl.org/dc/terms/description
  form:
    input_type: rich_text        # WYSIWYG (TinyMCE) editor on the edit form
  view:
    render_as: html              # render the stored markup as HTML (sanitized) on the show page
    search_results_truncate: 300 # optional; catalog snippet length, `false` to disable (default 230)
```

## Featured display

**`view: { position: featured }`** promotes a field out of the standard metadata table and renders it prominently near the top of the work show page:

- `field_visible?` returns false for a featured field (the same hook that hides `admin_only`/`editor_only` fields), so it is **not** duplicated in the attribute table.
- The `hyrax/base/_featured_attributes` partial renders every featured field above the metadata card. The default `hyrax/base/show.html.erb` includes this partial, so the directive works out of the box. Values are sanitized with the same allow-list as `Hyrax::Renderers::HtmlAttributeRenderer`, so a field that also declares `render_as: html` looks identical featured and in the table.

It pairs naturally with `render_as: html` for a rich-text "narrative" field, but works on any property:

```yaml
# add to either schema mode's `view:` block
  view:
    render_as: html        # optional: sanitize + render stored markup as HTML
    position: featured      # promote above the metadata table
```

Host applications that override `hyrax/base/show.html.erb` (or ship custom show themes) are responsible for rendering `<%= render 'featured_attributes', presenter: @presenter %>` wherever they want featured fields to appear; an override that omits it will simply not show them.

This is intentionally **not** covered by an m3 profile validator: the profile cannot know what an app's templates render.

## Profile validation

Saving a `Hyrax::FlexibleSchema` runs every validator in
`Hyrax.config.flexible_schema_validators`, in order. Each one inspects the profile and reports
what it finds as **errors**, which block the save, or **warnings**, which do not — a warning
means the profile is structurally valid but something in it will not behave as written.

A validator takes a validation context and records what it finds:

```ruby
module MyApp
  class MyProfileValidator < Hyrax::FlexibleSchemaValidators::BaseValidator
    def validate!
      properties.each do |name, config|
        add_warning(:my_message_key, property: name) if config['something_suspect']
      end
    end
  end
end
```

The context exposes `profile` (the raw hash), `properties` (its property definitions, with
malformed non-hash entries already dropped), `class_names`, `required_classes`, and `schemer`.
Pass `add_error`/`add_warning` a symbol to look the message up under
`hyrax.flexible_schema_validators.<validator_name>.<errors|warnings>.<key>`, or a string to use
it verbatim.

Register it in `config/initializers/hyrax.rb`, appending so Hyrax's own validators are kept:

```ruby
config.flexible_schema_validators += ['MyApp::MyProfileValidator']
```

Entries may be classes or class-name strings; names are resolved when a profile is validated,
so a validator does not need to be loaded at configuration time. Removing a validator is the
same operation in reverse (`-=`).

Validators are independent — none depends on another having run, and each reports every problem
it finds rather than stopping at the first. The list order is the order messages are reported
in, so an app may reorder it freely.

Two of Hyrax's validators warn about entries that cannot apply as written:

- `PropertyAliasValidator`: show pages read a property by its `name` through one reader, so a
  property declared under another key, such as `rights_statement_optional` with
  `name: rights_statement`, must store its values where the property keyed by that name does. It
  warns when there is no such property, or when the alias differs from it in `indexing:` keys
  (other than `facetable`, `stored_searchable`, `admin_only` and `editor_only`) or in
  multiplicity.
- `ContextClassValidator`: a context is set on an admin set for its works, so a property limited
  to a context never applies to a collection, admin set or file set. It warns when such a
  property lists one of those classes.

## Related features

- **Compound (hierarchical) metadata**: an m3 profile (or YAML schema) can declare a `type: hash` property whose members are separate properties naming it via `available_on: { properties: [...] }` — repeatable groups of sub-fields such as `contributors`, `titles`, or `relationships`. Member sub-property types include `string`, `controlled`, `url`, `work_or_url`, and `linked_record` (a reference to a row in a database table, with an inline search-or-create picker). See [`documentation/compound_fields.md`](compound_fields.md) for declaring compounds, the supported sub-property types, indexing, and show-page rendering.
- **URL Redirects** (`HYRAX_REDIRECTS_ENABLED`): when enabled, the redirects feature requires a `redirects` property in the m3 profile (when also Flipflop-enabled per tenant). See [`documentation/redirects.md`](redirects.md) for the full schema and gating model.
- **Copy permalink button** (Flipflop `copy_permalink_button`): a show-page button that copies the record's canonical UUID-based URL. See [`documentation/copy_permalink.md`](copy_permalink.md).

## Flexible TODOs
* add the schema loader
* add the flexible schema model
* make koppie flexible with includes
  * does collection resource get the right schema include?
  * resource form based near helper removed... do we need it?
* document steps to make existing app flexible

- generator options to add flexibility
  - app generator should have a flag to turn flexible metadata on or off
    - that flag should set the `flexible` configuration option to `true` or `false`
    - that flag should set the `flexible_classes` correctly
    - that flag should set the `admin_set_include_metadata`, `collection_include_metadata`, `file_set_include_metadata`, or `work_include_metadata` configuration options to `false` or `true`
