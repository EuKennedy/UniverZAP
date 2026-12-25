require 'rails_helper'

RSpec.describe Belezaki::ContactNameFullResyncJob do
  let(:base) { 'https://api.belezaki.com.br/api/agent/v1' }

  around { |example| with_modified_env(UNIVERZAP_AGENT_API_KEY: 'shared-key') { example.run } }

  # Ligar o app belezaki dispara a sondagem do salão.
  before do
    stub_request(:get, "#{base}/salon").to_return(status: 200, body: '{"name":"Bella"}',
                                                  headers: { 'Content-Type' => 'application/json' })
  end

  def cursor_key(account)
    format(Redis::RedisKeys::BELEZAKI_NAMES_CURSOR, account_id: account.id)
  end

  it 'clears the name-feed cursor of every connected account, and only theirs' do
    linked = create(:integrations_hook, :belezaki).account
    disabled = create(:integrations_hook, :belezaki).tap { |hook| hook.update!(status: 'disabled') }.account
    [linked, disabled].each { |account| Redis::Alfred.set(cursor_key(account), 'c-9') }

    described_class.perform_now

    expect(Redis::Alfred.get(cursor_key(linked))).to be_nil
    expect(Redis::Alfred.get(cursor_key(disabled))).to eq('c-9')
  ensure
    [linked, disabled].compact.each { |account| Redis::Alfred.delete(cursor_key(account)) }
  end
end
