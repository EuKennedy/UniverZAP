require 'rails_helper'

# Telefones fictícios (faixa 0000).
RSpec.describe Belezaki::ContactNameSyncService do
  subject(:sync) { described_class.new(account: account).perform }

  let(:account) { create(:account) }
  let(:base) { 'https://api.belezaki.com.br/api/agent/v1' }
  let(:json) { { 'Content-Type' => 'application/json' } }
  let(:cursor_key) { format(Redis::RedisKeys::BELEZAKI_NAMES_CURSOR, account_id: account.id) }

  around { |example| with_modified_env(UNIVERZAP_AGENT_API_KEY: 'shared-key') { example.run } }

  # Ligar o app belezaki dispara a sondagem do salão.
  before do
    stub_request(:get, "#{base}/salon")
      .to_return(status: 200, body: '{"name":"Bella","timezone":"America/Sao_Paulo"}', headers: json)
  end

  after { Redis::Alfred.delete(cursor_key) }

  def stub_feed(names, cursor: nil, next_cursor: 'c-1', has_more: false)
    url = cursor ? "#{base}/clients/names?cursor=#{cursor}" : "#{base}/clients/names"
    stub_request(:get, url)
      .with(headers: { 'X-Tenant-External-Id' => 'ext-1' })
      .to_return(status: 200, body: { names: names, next_cursor: next_cursor, has_more: has_more }.to_json, headers: json)
  end

  context 'when the account is not linked to a salon' do
    it 'does not call belezaki' do
      sync
      expect(a_request(:any, /clients/)).not_to have_been_made
    end
  end

  context 'when the account is linked' do
    before { create(:integrations_hook, :belezaki, account: account) }

    it 'renames the contact to the name the salon saved, over the WhatsApp profile name' do
      contact = create(:contact, account: account, name: 'Mah 💅', phone_number: '+5511900000001')
      stub_feed([{ phone: '5511900000001', name: 'Maria Souza', client_id: 'c1' }])

      sync

      expect(contact.reload.name).to eq('Maria Souza')
      expect(a_request(:post, "#{base}/clients/names")).not_to have_been_made
    end

    it 'finds the contact stored without the 9th digit' do
      contact = create(:contact, account: account, name: 'Mah', phone_number: '+551100000001')
      stub_feed([{ phone: '5511900000001', name: 'Maria Souza', client_id: 'c1' }])

      sync

      expect(contact.reload.name).to eq('Maria Souza')
    end

    it 'sends the contact name back when belezaki has none, and never the other way round' do
      contact = create(:contact, account: account, name: 'Joana Prado', phone_number: '+5511900000002')
      stub_feed([{ phone: '5511900000002', name: nil, client_id: 'c2' }])
      fill = stub_request(:post, "#{base}/clients/names")
             .with(body: { names: [{ phone: '+5511900000002', name: 'Joana Prado' }] }.to_json)
             .to_return(status: 201, body: '{"results":[{"phone":"+5511900000002","status":"filled"}]}', headers: json)

      sync

      expect(fill).to have_been_requested
      expect(contact.reload.name).to eq('Joana Prado')
    end

    it 'leaves contacts of other accounts alone' do
      other = create(:contact, name: 'Outra', phone_number: '+5511900000001')
      stub_feed([{ phone: '5511900000001', name: 'Maria Souza', client_id: 'c1' }])

      sync

      expect(other.reload.name).to eq('Outra')
    end

    it 'walks every page and resumes from the last cursor on the next run' do
      first = create(:contact, account: account, name: 'A', phone_number: '+5511900000003')
      second = create(:contact, account: account, name: 'B', phone_number: '+5511900000004')
      stub_feed([{ phone: '5511900000003', name: 'Ana Lima', client_id: 'c3' }], next_cursor: 'c-1', has_more: true)
      stub_feed([{ phone: '5511900000004', name: 'Bia Melo', client_id: 'c4' }], cursor: 'c-1', next_cursor: 'c-2')

      sync

      expect([first.reload.name, second.reload.name]).to eq(['Ana Lima', 'Bia Melo'])
      expect(Redis::Alfred.get(cursor_key)).to eq('c-2')

      later = stub_feed([], cursor: 'c-2', next_cursor: 'c-2')
      described_class.new(account: account).perform
      expect(later).to have_been_requested
    end

    it 'keeps the cursor where it was when the fill fails, so the page is retried' do
      allow_any_instance_of(Ai::Belezaki::AgentClient).to receive(:sleep) # rubocop:disable RSpec/AnyInstance
      Redis::Alfred.set(cursor_key, 'c-0')
      create(:contact, account: account, name: 'Joana Prado', phone_number: '+5511900000002')
      stub_feed([{ phone: '5511900000002', name: nil, client_id: 'c2' }], cursor: 'c-0', next_cursor: 'c-1')
      stub_request(:post, "#{base}/clients/names").to_return(status: 500, body: '{"message":"boom"}', headers: json)

      expect { sync }.to raise_error(Ai::Belezaki::AgentClient::Error)
      expect(Redis::Alfred.get(cursor_key)).to eq('c-0')
    end
  end
end
