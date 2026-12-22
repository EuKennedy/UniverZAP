# "Entrar com o univerhub". Return URL registered in the hub: <FRONTEND_URL>/univerhub/callback
#
# The hub only signs in people who ALREADY have a user here, found by the
# e-mail, and only when the hub says that e-mail was confirmed there. It never
# creates a user or an account. The way in is the one Google sign-in uses: back
# to the login page with a one-time sso_auth_token.
class Univerhub::LoginsController < ApplicationController
  COOKIE = :univerhub_login

  before_action { response.headers['Cache-Control'] = 'no-store' }

  rescue_from(*Univerhub::OpenIdService::CONNECTION_ERRORS) do |error|
    Rails.logger.error("[univerhub] #{error.class}: #{error.message}")
    back_to_login('univerhub-failed')
  end

  def show
    attempt = JSON.parse(cookies.encrypted[COOKIE] || '{}')
    cookies.delete(COOKIE)
    return back_to_login('univerhub-failed') unless started_here?(attempt)
    return back_to_login('univerhub-cancelled') if params[:error] == 'access_denied'

    claims = hub.claims(code: params[:code].to_s, attempt: attempt)
    return back_to_login('univerhub-email') unless claims['email_verified'] == true

    sign_in_by_email(claims['email'])
  end

  def new
    attempt = Univerhub::OpenIdService.new_attempt
    cookies.encrypted[COOKIE] = {
      value: attempt.to_json, expires: 10.minutes, httponly: true, same_site: :lax, secure: Rails.env.production?
    }
    redirect_to hub.authorization_url(attempt), allow_other_host: true
  end

  private

  def hub
    @hub ||= Univerhub::OpenIdService.new
  end

  def started_here?(attempt)
    return false if attempt['state'].blank? || (params[:iss].present? && params[:iss] != hub.issuer)

    ActiveSupport::SecurityUtils.secure_compare(params[:state].to_s, attempt['state'])
  end

  def sign_in_by_email(email)
    user = User.from_email(email)
    return back_to_login('no-account-found') unless user&.active_for_authentication?
    # The hub stands in for the password only, never for the second step.
    return back_to_login('univerhub-mfa') if user.mfa_enabled?

    redirect_to user.generate_sso_link, allow_other_host: true
  end

  def back_to_login(error)
    redirect_to "#{ENV.fetch('FRONTEND_URL', '')}/app/login?#{{ error: error }.to_query}", allow_other_host: true
  end
end
