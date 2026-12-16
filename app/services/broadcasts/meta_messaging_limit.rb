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
    window(inbox, now).distinct.count('broadcast_recipients.contact_id')
  end

  # Limite cheio: a hora em que abre a primeira vaga, quando o envio mais antigo
  # da janela completa 24h. nil enquanto há vaga ou se a conta não tem limite.
  def self.resumes_at(inbox, now: Time.current)
    limit = new(inbox).daily_limit
    return if limit.nil? || reached(inbox, now: now) < limit

    window(inbox, now).minimum('broadcast_recipients.sent_at')&.+(24.hours)
  end

  def self.window(inbox, now)
    waba = inbox.channel.provider_config['business_account_id']
    channels = Channel::Whatsapp.where("provider_config ->> 'business_account_id' = ?", waba).select(:id)
    inboxes = Inbox.where(channel_type: 'Channel::Whatsapp', channel_id: channels).select(:id)
    BroadcastRecipient.joins(:broadcast).where(broadcasts: { inbox_id: inboxes }).where(sent_at: 24.hours.ago(now)..)
  end
  private_class_method :window

  def initialize(inbox)
    @channel = inbox.channel
  end

  def daily_limit
    TIERS.fetch(tier, TIERS[FALLBACK_TIER])
  end

  def tier
    cached = Rails.cache.read(cache_key)
    return cached if cached

    fetched = graph(waba_id, 'whatsapp_business_manager_messaging_limit')
    Rails.cache.write(cache_key, fetched, expires_in: CACHE_TTL) if fetched
    fetched || FALLBACK_TIER
  end

  # Nota do número na Meta (GREEN, YELLOW ou RED). Só com nota alta a Meta sobe
  # o limite; nil quando ela não responde.
  def quality
    phone_id = @channel.provider_config['phone_number_id']
    Rails.cache.fetch("broadcasts:meta_quality:#{phone_id}", expires_in: CACHE_TTL, skip_nil: true) do
      graph(phone_id, 'quality_rating')
    end
  end

  private

  def graph(node, field)
    response = HTTParty.get(
      "#{ENV.fetch('WHATSAPP_CLOUD_BASE_URL', 'https://graph.facebook.com')}/#{api_version}/#{node}",
      query: { fields: field },
      headers: { 'Authorization' => "Bearer #{@channel.provider_config['api_key']}" }
    )
    response.parsed_response[field] if response.success?
  rescue StandardError => e
    Rails.logger.warn("[Broadcasts::MetaMessagingLimit] #{node} #{field} #{e.class}: #{e.message}")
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
