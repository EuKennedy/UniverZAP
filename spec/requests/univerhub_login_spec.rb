require 'rails_helper'

RSpec.describe 'Entrar com o univerhub', type: :request do
  let(:issuer) { 'https://hub.test' }
  let(:key) { OpenSSL::PKey.generate_key('ED25519') }
  let(:signer) { key }
  let(:user) { create(:user, account: create(:account)) }
  let(:claims) { {} }

  around do |example|
    with_modified_env(
      FRONTEND_URL: 'http://www.example.com', UNIVERHUB_ISSUER: issuer, UNIVERHUB_CLIENT_ID: 'zap', UNIVERHUB_CLIENT_SECRET: 'shh'
    ) { example.run }
  end

  def encode(value)
    Base64.urlsafe_encode64(value, padding: false)
  end

  def id_token(nonce)
    body = { iss: issuer, aud: 'zap', sub: 'p1', email: user.email, email_verified: true, nonce: nonce, exp: 5.minutes.from_now.to_i }.merge(claims)
    signed = "#{encode({ alg: 'EdDSA', kid: 'k' }.to_json)}.#{encode(body.to_json)}"
    "#{signed}.#{encode(signer.sign(nil, signed))}"
  end

  def stub_hub
    stub_request(:get, "#{issuer}/.well-known/openid-configuration").to_return(
      body: { authorization_endpoint: "#{issuer}/authorize", token_endpoint: "#{issuer}/token", jwks_uri: "#{issuer}/jwks" }.to_json
    )
    stub_request(:get, "#{issuer}/jwks").to_return(
      body: { keys: [{ kid: 'k', kty: 'OKP', crv: 'Ed25519', x: encode(key.raw_public_key) }] }.to_json
    )
  end

  # Answers only the app's own secret and the verifier of this very attempt (PKCE).
  def stub_token(asked)
    stub_request(:post, "#{issuer}/token").with(basic_auth: %w[zap shh]) do |request|
      verifier = Rack::Utils.parse_query(request.body)['code_verifier']
      asked['code_challenge'] == encode(Digest::SHA256.digest(verifier))
    end.to_return(body: { id_token: id_token(asked['nonce']) }.to_json)
  end

  # Button -> hub -> back. Returns where the person ended up.
  def enter(back = {})
    stub_hub
    get '/univerhub/login'
    asked = Rack::Utils.parse_query(URI(response.location).query)
    stub_token(asked)
    get '/univerhub/callback', params: { code: 'c', state: asked['state'], iss: issuer }.merge(back)
    URI(response.location)
  end

  it 'signs in who already has a user, through the one-time token of the login page' do
    query = Rack::Utils.parse_query(enter.query)
    expect(query['email']).to eq(user.email)
    expect(user.valid_sso_auth_token?(query['sso_auth_token'])).to be(true)
  end

  it 'refuses a return this browser did not start, and says when the person cancelled' do
    expect(enter(state: 'other').query).to eq('error=univerhub-failed')
    expect(enter(iss: 'https://golpe.example').query).to eq('error=univerhub-failed')
    expect(enter(error: 'access_denied').query).to eq('error=univerhub-cancelled')
  end

  {
    'an e-mail the hub did not confirm' => [{ email_verified: false }, 'univerhub-email'],
    'an e-mail with no user here' => [{ email: 'ninguem@example.com' }, 'no-account-found'],
    'an answer for another app' => [{ aud: 'other' }, 'univerhub-failed'],
    'an answer for another attempt' => [{ nonce: 'other' }, 'univerhub-failed'],
    'an expired answer' => [{ exp: 1 }, 'univerhub-failed']
  }.each do |what, (changed, error)|
    context "with #{what}" do
      let(:claims) { changed }

      it('does not sign in') { expect(enter.query).to eq("error=#{error}") }
    end
  end

  context 'with an answer signed by someone else' do
    let(:signer) { OpenSSL::PKey.generate_key('ED25519') }

    it('does not sign in') { expect(enter.query).to eq('error=univerhub-failed') }
  end
end
