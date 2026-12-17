require 'rails_helper'

RSpec.describe 'Broadcasts smart dispatch API', type: :request do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
  let(:quiet) { create(:contact, account: account, name: 'Carla Dias', phone_number: '+5531900000001') }
  let(:opted) { create(:contact, account: account, phone_number: '+5531900000002', custom_attributes: { 'opt_out_disparos' => true }) }
  let(:broadcast) do
    create(:broadcast, account: account, inbox: inbox, audience: { 'contact_ids' => [quiet.id, opted.id] },
                       message: { 'messages' => [{ 'text' => 'Oi {primeiro_nome}, sua {servico}?' }] })
  end
  let(:base) { "/api/v1/accounts/#{account.id}/broadcasts" }

  it 'pré-visualiza quem recebe, quem fica de fora e o texto de cada um' do
    get "#{base}/#{broadcast.id}/audience_preview", headers: admin.create_new_auth_token

    body = response.parsed_body
    expect(body).to include('count' => 2, 'new_count' => 2, 'eligible_count' => 1)
    expect(body['excluded']).to eq('opted_out' => 1, 'recent_activity' => 0)
    row = body['sample'].find { |item| item['contact_id'] == quiet.id }
    expect(row).to include('text' => 'Oi Carla, sua ?', 'missing_variables' => ['servico'], 'skip_reason' => nil)
    expect(body['estimate']).to include('per_hour' => 30, 'per_day' => 150, 'days' => 1, 'window_start' => 9, 'window_end' => 19)
  end

  it 'no disparo oficial a estimativa vem do limite da conta na Meta' do
    channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
    broadcast.update!(inbox: channel.inbox, mode: 'official')
    allow(Broadcasts::MetaMessagingLimit).to receive(:new).and_return(instance_double(Broadcasts::MetaMessagingLimit, daily_limit: 250))

    get "#{base}/#{broadcast.id}/audience_preview", headers: admin.create_new_auth_token

    expect(response.parsed_body['estimate']).to eq('official' => true, 'meta_limit' => 250, 'unlimited' => false, 'per_day' => 250, 'days' => 1)
  end

  it 'no oficial a amostra traz o texto do template de cada contato e conta quem já está na fila' do
    channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
    template = { 'name' => 'sample_shipping_confirmation', 'language' => 'id', 'processed_params' => { 'body' => { '1' => '{contact.name}' } } }
    broadcast.update!(inbox: channel.inbox, mode: 'official', message: { 'template' => template })
    create(:broadcast_recipient, broadcast: broadcast, contact: quiet, status: :pending)
    allow(Broadcasts::MetaMessagingLimit).to receive(:new).and_return(instance_double(Broadcasts::MetaMessagingLimit, daily_limit: 250))

    get "#{base}/#{broadcast.id}/audience_preview", headers: admin.create_new_auth_token

    body = response.parsed_body
    expect(body['eligible_count']).to eq(1)
    expect(body['sample'].first['text']).to eq("Paket Anda sudah dikirim. Paket akan sampai dalam #{opted.name} hari kerja.")
  end

  it 'lançar com horário futuro deixa agendado' do
    broadcast.update!(scheduled_at: 2.days.from_now)

    post "#{base}/#{broadcast.id}/launch", headers: admin.create_new_auth_token

    expect(broadcast.reload).to be_status_scheduled
    expect(enqueued_jobs.last[:job]).to eq(Broadcasts::DispatchJob)
  end

  it 'pausar grava o motivo manual e o relatório traz as contagens' do
    create(:broadcast_recipient, broadcast: broadcast, contact: quiet, status: :sent, sent_at: Time.current, replied_at: Time.current)
    create(:broadcast_recipient, broadcast: broadcast, contact: opted, status: :skipped, skip_reason: 'opted_out')
    post "#{base}/#{broadcast.id}/pause", headers: admin.create_new_auth_token

    get "#{base}/#{broadcast.id}/recipients", headers: admin.create_new_auth_token

    body = response.parsed_body
    expect(body['pause_reason']).to eq('manual')
    expect(body['counts']).to include('sent' => 1, 'replied' => 1, 'skipped' => 1, 'skipped_by_reason' => { 'opted_out' => 1 })
  end

  it 'retomar segue de onde parou: quem faltava continua na fila' do
    broadcast.update!(status: :paused, pause_reason: 'manual')
    waiting = create(:broadcast_recipient, broadcast: broadcast, contact: quiet, status: :pending)

    post "#{base}/#{broadcast.id}/launch", headers: admin.create_new_auth_token

    expect(broadcast.reload).to be_status_running
    expect(broadcast.pause_reason).to be_nil
    expect(waiting.reload).to be_status_pending
    expect(enqueued_jobs.last[:job]).to eq(Broadcasts::DispatchJob)
  end

  it 'reenvia quem falhou por pagamento da conta na Meta e retoma' do
    broadcast.update!(status: :paused, pause_reason: 'manual')
    conversation = create(:conversation, account: account, inbox: inbox, contact: quiet)
    refused = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, status: :failed,
                               content_attributes: { external_error: '131042: Business eligibility payment issue' })
    create(:broadcast_recipient, broadcast: broadcast, contact: quiet, status: :sent, sent_at: Time.current, message: refused)

    get "#{base}/#{broadcast.id}/recipients", headers: admin.create_new_auth_token
    expect(response.parsed_body['counts']).to include('retryable' => 1)

    post "#{base}/#{broadcast.id}/retry_failed", headers: admin.create_new_auth_token

    expect(broadcast.reload).to be_status_running
    expect(broadcast.broadcast_recipients.status_pending.count).to eq(1)
  end

  it 'a cópia não manda de novo para quem já recebeu a original' do
    conversation = create(:conversation, account: account, inbox: inbox, contact: quiet)
    delivered = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, status: :delivered)
    create(:broadcast_recipient, broadcast: broadcast, contact: quiet, status: :sent, sent_at: Time.current, message: delivered)
    payment = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, status: :failed,
                               content_attributes: { external_error: '131042: Business eligibility payment issue' })
    create(:broadcast_recipient, broadcast: broadcast, contact: opted, status: :sent, sent_at: Time.current, message: payment)

    post "#{base}/#{broadcast.id}/duplicate", headers: admin.create_new_auth_token

    copy = Broadcast.find(response.parsed_body['id'])
    expect(copy.audience['skip_received_from']).to eq([broadcast.id])
    expect(Broadcasts::AudienceResolver.new(copy).already_reached_ids).to eq([quiet.id])
  end

  it 'pede variações à IA da conta' do
    allow(Broadcasts::VariationSuggestionService).to receive(:new).and_return(instance_double(Broadcasts::VariationSuggestionService,
                                                                                              perform: %w[A B]))

    post "#{base}/variations", params: { text: 'Oi' }, headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body).to eq('variations' => %w[A B])
  end

  it 'lista com as contagens de cada disparo' do
    create(:broadcast_recipient, broadcast: broadcast, contact: quiet, status: :sent, sent_at: Time.current, replied_at: Time.current)
    create(:broadcast_recipient, broadcast: broadcast, contact: opted, status: :skipped, skip_reason: 'opted_out')

    get base, headers: admin.create_new_auth_token

    expect(response.parsed_body.first).to include('recipients_count' => 2, 'sent_count' => 1, 'replied_count' => 1, 'skipped_count' => 1,
                                                  'failed_count' => 0, 'pending_count' => 0)
  end

  it 'conta como falha no cartão o envio que a Meta recusou depois' do
    conversation = create(:conversation, account: account, inbox: inbox, contact: quiet)
    refused = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, status: :failed)
    create(:broadcast_recipient, broadcast: broadcast, contact: quiet, status: :sent, sent_at: Time.current, message: refused)

    get base, headers: admin.create_new_auth_token

    expect(response.parsed_body.first).to include('sent_count' => 1, 'failed_count' => 1)
  end

  it 'mostra os números do topo e o uso de hoje da conexão' do
    create(:broadcast_recipient, broadcast: broadcast, contact: quiet, status: :sent, sent_at: Time.current, replied_at: Time.current)
    create(:scheduled_message, conversation: create(:conversation, account: account, inbox: inbox))

    get "#{base}/stats", headers: admin.create_new_auth_token

    body = response.parsed_body
    expect(body).to include('sent_7d' => 1, 'scheduled' => 1, 'reply_rate_30d' => 100, 'opted_out' => 1)
    expect(body['connections']).to eq([{ 'inbox_id' => inbox.id, 'name' => inbox.name, 'today' => 1, 'last_hour' => 1,
                                         'daily_cap' => 150, 'hourly_cap' => 30 }])
  end

  it 'na conexão oficial o uso é de 24h contra o limite da conta na Meta' do
    channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
    broadcast.update!(inbox: channel.inbox, mode: 'official')
    create(:broadcast_recipient, broadcast: broadcast, contact: quiet, status: :sent, sent_at: 23.hours.ago)
    create(:broadcast_recipient, broadcast: broadcast, contact: opted, status: :sent, sent_at: 25.hours.ago)
    limit = instance_double(Broadcasts::MetaMessagingLimit, daily_limit: 2_000, quality: 'YELLOW')
    allow(Broadcasts::MetaMessagingLimit).to receive(:new).and_return(limit)

    get "#{base}/stats", headers: admin.create_new_auth_token

    expected = { 'inbox_id' => channel.inbox.id, 'name' => channel.inbox.name, 'official' => true, 'today' => 1, 'daily_cap' => 2_000,
                 'quality' => 'YELLOW' }
    expect(response.parsed_body['connections']).to eq([expected])
  end

  it 'duplica em rascunho sem destinatários' do
    broadcast.update!(status: :completed, pause_reason: 'failures')
    create(:broadcast_recipient, broadcast: broadcast, contact: quiet, status: :sent, sent_at: Time.current)

    post "#{base}/#{broadcast.id}/duplicate", headers: admin.create_new_auth_token

    body = response.parsed_body
    expect(body).to include('status' => 'draft', 'recipients_count' => 0, 'pause_reason' => nil, 'inbox_id' => inbox.id)
    expect(body['name']).to include(broadcast.name)
    expect(body['message']).to eq(broadcast.message)
  end

  it 'filtra o relatório e exporta CSV' do
    create(:broadcast_recipient, broadcast: broadcast, contact: quiet, status: :sent, sent_at: Time.current)
    create(:broadcast_recipient, broadcast: broadcast, contact: opted, status: :skipped, skip_reason: 'opted_out')

    get "#{base}/#{broadcast.id}/recipients", params: { filter: 'skipped' }, headers: admin.create_new_auth_token
    expect(response.parsed_body['recipients'].pluck('name')).to eq([opted.name])

    get "#{base}/#{broadcast.id}/export", params: { filter: 'sent' }, headers: admin.create_new_auth_token
    expect(response.media_type).to eq('text/csv')
    expect(response.body.lines.size).to eq(2)
    expect(response.body).to include('Carla Dias')
  end
end
