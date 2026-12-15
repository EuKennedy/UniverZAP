# Quantas pessoas diferentes a conta da Meta deixa receber template numa janela
# móvel de 24h. Cada portfólio tem o seu limite (250, 2 mil, 10 mil, 100 mil ou
# ilimitado) e a Meta sobe sozinha conforme o uso, então o número vem dela, não
# de um teto fixo nosso. `nil` = ilimitado.
class Broadcasts::MetaMessagingLimit
  TIERS = {
    'TIER_50' => 50, 'TIER_250' => 250, 'TIER_1K' => 1_000, 'TIER_2K' => 2_000,
    'TIER_10K' => 10_000, 'TIER_100K' => 100_000, 'TIER_UNLIMITED' => nil
  }.freeze
  # Sem resposta da Meta, segue no menor limite de conta nova até a próxima consulta.
  FALLBACK_TIER = 'TIER_250'.freeze
  CACHE_TTL = 1.hour

  # Pessoas diferentes que receberam disparo nas últimas 24h por qualquer caixa
  # da mesma WABA: o limite é do portfólio, não da caixa.
  def self.reached(inbox, now: Time.current)
    waba = inbox.channel.provider_config['business_account_id']
    channels = Channel::Whatsapp.where("provider_config ->> 'business_account_id' = ?", waba).select(:id)
    inboxes = Inbox.where(channel_type: 'Channel::Whatsapp', channel_id: channels).select(:id)
    BroadcastRecipient.joins(:broadcast).where(broadcasts: { inbox_id: inboxes }).where(sent_at: 24.hours.ago(now)..).distinct.count(:contact_id)
  end

  def initialize(inbox)
    @channel = inbox.channel
  end

  def daily_limit
    TIERS.fetch(tier, TIERS[FALLBACK_TIER])
  end

  def tier
    cached = Rails.cache.read(cache_key)
    return cached if cached

    fetched = fetch_tier
    Rails.cache.write(cache_key, fetched, expires_in: CACHE_TTL) if fetched
    fetched || FALLBACK_TIER
  end

  private

  def fetch_tier
    response = HTTParty.get(
      "#{ENV.fetch('WHATSAPP_CLOUD_BASE_URL', 'https://graph.facebook.com')}/#{api_version}/#{waba_id}",
      query: { fields: 'whatsapp_business_manager_messaging_limit' },
      headers: { 'Authorization' => "Bearer #{@channel.provider_config['api_key']}" }
    )
    response.parsed_response['whatsapp_business_manager_messaging_limit'] if response.success?
  rescue StandardError => e
    Rails.logger.warn("[Broadcasts::MetaMessagingLimit] waba=#{waba_id} #{e.class}: #{e.message}")
    nil
  end

  def api_version
    GlobalConfigService.load('WHATSAPP_API_VERSION', 'v22.0')
  end

  def waba_id
    @channel.provider_config['business_account_id']
  end

  def cache_key
    "broadcasts:meta_messaging_limit:#{waba_id}"
  end
end
