# OpenID Connect client for "Entrar com o univerhub" (authorization code + PKCE).
# Every answer that is not exactly what we asked for raises Refused.
class Univerhub::OpenIdService
  Refused = Class.new(StandardError)
  CONNECTION_ERRORS = [
    Refused, HTTParty::Error, SocketError, Timeout::Error, SystemCallError, OpenSSL::OpenSSLError, JSON::ParserError, ArgumentError, KeyError
  ].freeze

  # What the browser keeps while the person is at the hub.
  def self.new_attempt
    { 'state' => SecureRandom.urlsafe_base64(32), 'nonce' => SecureRandom.urlsafe_base64(32), 'verifier' => SecureRandom.urlsafe_base64(48) }
  end

  def authorization_url(attempt)
    query = {
      response_type: 'code', client_id: client_id, redirect_uri: redirect_uri, scope: 'openid profile email',
      state: attempt['state'], nonce: attempt['nonce'],
      code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(attempt['verifier']), padding: false), code_challenge_method: 'S256'
    }
    "#{provider.fetch('authorization_endpoint')}?#{query.to_query}"
  end

  def claims(code:, attempt:)
    response = HTTParty.post(
      provider.fetch('token_endpoint'),
      basic_auth: { username: client_id, password: ENV.fetch('UNIVERHUB_CLIENT_SECRET') },
      body: { grant_type: 'authorization_code', code: code, redirect_uri: redirect_uri, code_verifier: attempt.fetch('verifier') },
      timeout: 10
    )
    raise Refused, "token endpoint answered #{response.code}" unless response.success?

    payload = verified_payload(JSON.parse(response.body).fetch('id_token'))
    raise Refused, 'id_token is not for this sign-in' unless payload['nonce'] == attempt['nonce'] && current?(payload)

    payload
  end

  def issuer
    ENV['UNIVERHUB_ISSUER'].presence || 'https://accounts.univer.beauty'
  end

  private

  # ruby-jwt needs an extra native gem for Ed25519; OpenSSL already does it.
  def verified_payload(id_token)
    signed, _, signature = id_token.rpartition('.')
    header, payload = signed.split('.', 2).map { |part| JSON.parse(Base64.urlsafe_decode64(part)) }
    jwk = get(provider.fetch('jwks_uri')).fetch('keys').find { |key| key['kid'] == header['kid'] && key['crv'] == 'Ed25519' }
    raise Refused, 'id_token signed with an unknown key' unless jwk

    key = OpenSSL::PKey.new_raw_public_key('ED25519', Base64.urlsafe_decode64(jwk.fetch('x')))
    raise Refused, 'id_token has a bad signature' unless key.verify(nil, Base64.urlsafe_decode64(signature), signed)

    payload
  end

  def current?(payload)
    payload['iss'] == issuer && Array(payload['aud']) == [client_id] && payload['exp'].to_i > Time.current.to_i
  end

  def provider
    @provider ||= get("#{issuer}/.well-known/openid-configuration")
  end

  def get(url)
    response = HTTParty.get(url, timeout: 10)
    raise Refused, "#{url} answered #{response.code}" unless response.success?

    JSON.parse(response.body)
  end

  def client_id
    ENV.fetch('UNIVERHUB_CLIENT_ID')
  end

  def redirect_uri
    "#{ENV.fetch('FRONTEND_URL')}/univerhub/callback"
  end
end
