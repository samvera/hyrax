# frozen_string_literal: true

##
# A mixin for Hyrax support methods. This is meant to be included in
# `ApplicationController`.
#
# @note private methods within this module are normally still "public API",
#   since they are meant to be called by inheriting controllers.
module Hyrax::Controller
  extend ActiveSupport::Concern

  included do
    self.search_state_class = Hyrax::SearchState

    # Adds Hydra behaviors into the application controller
    include Hydra::Controller::ControllerBehavior
    helper_method :create_work_presenter, :render_bookmarks_control?
    before_action :set_locale
    before_action :check_read_only, except: [:show, :index]

    class_attribute :search_service_class
    self.search_service_class = Hyrax::SearchService
  end

  # Provide a place for Devise to send the user to after signing in
  def user_root_path
    hyrax.dashboard_path
  end

  # Ensure that the locale choice is persistent across requests, but only
  # when it differs from the default. Appending +?locale=+ for the default
  # locale on every URL pollutes sitemaps, canonical tags, and outbound
  # links, which causes search engines to index and rank duplicate
  # locale-parameterized URLs as canonical.
  def default_url_options
    return super if I18n.locale == I18n.default_locale

    super.merge(locale: I18n.locale)
  end

  # @note for Blacklight 6/7 compatibility
  def search_results(*args)
    return super if defined?(super) # use the upstream if present (e.g. in BL 6)

    search_service(*args).search_results
  end

  ##
  # @note for Blacklight 6/7 compatibility
  def search_service(*args, **search_params)
    search_params.merge!(args.last) if args.last.is_a?(Hash)
    return super if defined?(super) && search_params.empty?

    search_service_class.new(config: blacklight_config,
                             scope: self,
                             user_params: search_params,
                             search_builder_class: blacklight_config.search_builder_class)
  end

  private

  def render_bookmarks_control?
    Flipflop.bookmarks? && super
  end

  ##
  # @api public
  #
  # @return [#[]] a resolver for Hyrax's Transactions; this *should* be a
  #   thread-safe {Dry::Container}, but callers to this method should strictly
  #   use +#[]+ for access.
  #
  # @example
  #   transactions['change_set.create_work'].call(my_form)
  #
  # @see Hyrax::Transactions::Container
  # @see Hyrax::Transactions::Transaction
  # @see https://dry-rb.org/gems/dry-container
  def transactions
    Hyrax::Transactions::Container
  end

  def set_locale
    I18n.locale = params[:locale] || I18n.default_locale
  end

  # render a json response for +response_type+
  def render_json_response(response_type: :success, message: nil, options: {})
    json_body = Hyrax::API.generate_response_body(response_type: response_type, message: message, options: options)
    render json: json_body, status: response_type
  end

  # Called by Hydra::Controller::ControllerBehavior when CanCan::AccessDenied is caught
  # @param [CanCan::AccessDenied] exception error to handle
  def deny_access(exception)
    # For the JSON message, we don't want to display the default CanCan messages,
    # just custom Hydra messages such as "This item is under embargo.", etc.
    json_message = exception.message if exception.is_a? Hydra::AccessDenied
    if current_user&.persisted?
      deny_access_for_current_user(exception, json_message)
    else
      deny_access_for_anonymous_user(exception, json_message)
    end
  end

  def deny_access_for_current_user(exception, json_message)
    respond_to do |wants|
      wants.html do
        if [:show, :edit, :create, :update, :destroy].include? exception.action
          render 'hyrax/base/unauthorized', status: :unauthorized
        else
          redirect_to main_app.root_url, alert: exception.message
        end
      end
      wants.json { render_json_response(response_type: :forbidden, message: json_message) }
    end
  end

  def deny_access_for_anonymous_user(exception, json_message)
    session['user_return_to'] = request.url
    respond_to do |wants|
      wants.html { redirect_to main_app.new_user_session_path, alert: exception.message }
      wants.json { render_json_response(response_type: :unauthorized, message: json_message) }
    end
  end

  # Redirect all deposit and edit requests with warning message when in read only mode
  def check_read_only
    return unless Flipflop.read_only?
    # Allows feature to be turned off
    return if self.class.to_s == Hyrax::Admin::StrategiesController.to_s
    redirect_to root_path, flash: { error: t('hyrax.read_only') }
  end
end
