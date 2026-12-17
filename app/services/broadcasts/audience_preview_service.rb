# "Quem vai receber?" antes de confirmar o disparo. Só lê, nunca grava.
#
# Devolve o total do público, quantos ficam de fora pela guarda (opt-out, em
# atendimento agora), uma amostra com o texto EXATO que cada um receberia
# (versão sorteada + spintax + variáveis), quem tem variável vazia e uma
# estimativa de quanto tempo a cadência leva para chegar em todos.
# `unconsented_count` é quem nunca falou com o salão (veio de grupo/CSV frio):
# fora do público até o disparo ter a confirmação gravada.
class Broadcasts::AudiencePreviewService
  SAMPLE_SIZE = 20

  def initialize(broadcast)
    @broadcast = broadcast
    @account = broadcast.account
  end

  def perform
    resolver = Broadcasts::AudienceResolver.new(@broadcast)
    ids = resolver.contact_ids
    cold = resolver.missing_phone_numbers.length
    fresh = ids - @broadcast.broadcast_recipients.pluck(:contact_id)
    blocked = Broadcasts::RecipientGuard.blocked_ids(@account, fresh, quiet_hours: @broadcast.quiet_hours)
    eligible = eligible_count(fresh, cold, blocked)

    {
      count: ids.length + cold, new_count: fresh.length + cold, eligible_count: eligible,
      excluded: excluded_counts(blocked, resolver),
      unconsented_count: resolver.unconsented_contact_ids.length,
      cold_contacts_confirmed: @broadcast.cold_contacts_confirmed?,
      sample: sample(fresh.presence || queued, blocked),
      estimate: estimate(eligible)
    }
  end

  private

  def excluded_counts(blocked, resolver)
    counts = blocked.transform_values(&:length)
    reached = resolver.already_reached_ids.length
    reached.positive? ? counts.merge(already_received: reached) : counts
  end

  # Quem já está na fila de uma campanha pausada ou esperando a Meta também vai
  # receber: sem isso a tela dizia "0 vão receber" com gente na fila.
  def eligible_count(fresh, cold, blocked)
    fresh.length + cold - blocked.values.sum(&:length) + queued.length
  end

  def queued
    @queued ||= @broadcast.broadcast_recipients.status_pending.pluck(:contact_id)
  end

  def sample(ids, blocked)
    contacts = @account.contacts.where(id: ids).order(:id).limit(SAMPLE_SIZE).to_a
    best = Broadcasts::BestTimeService.new(@account, window: @broadcast.send_window).best_hours(contacts.map(&:id))
    contacts.map { |contact| sample_row(contact, blocked, best[contact.id]) }
  end

  def sample_row(contact, blocked, best_hour)
    {
      contact_id: contact.id, name: contact.name, phone: contact.phone_number,
      skip_reason: blocked.find { |_, list| list.include?(contact.id) }&.first,
      best_hour: best_hour
    }.merge(official_template? ? { text: template_text(contact), missing_variables: [] } : rendered(contact))
  end

  def rendered(contact)
    conversation = contact.conversations.where(inbox_id: @broadcast.inbox_id).order(:id).last
    renderer = Broadcasts::MessageRenderer.new(contact: contact, conversation: conversation, seed: contact.id)
    part = first_part
    { text: renderer.render(part['text'].presence || part['caption'], variants: part['variants']),
      missing_variables: renderer.missing_variables(part['text'], part['caption'], part['variants']) }
  end

  def official_template?
    return @official_template if defined?(@official_template)

    @official_template = @broadcast.official? && @broadcast.message&.dig('template').present? &&
                         @broadcast.inbox.present? && @broadcast.inbox.channel.respond_to?(:message_templates)
  end

  # O texto exato que esse contato recebe no template oficial.
  def template_text(contact)
    Broadcasts::TemplateText.new(@broadcast.inbox, Broadcasts::ContactTokenResolver.new(contact).resolve(@broadcast.message['template'])).to_s
  end

  def first_part
    message = @broadcast.message || {}
    list = message['messages']
    (list.is_a?(Array) && list.first) || message
  end

  # Ritmo real: o menor entre o teto por hora e o que o intervalo médio deixa
  # sair; por dia, o menor entre o teto diário e as horas da janela.
  # Na API oficial o ritmo é o limite da conta na Meta (nil = ilimitado).
  def estimate(count)
    return official_estimate(count) if @broadcast.official?

    window = @broadcast.send_window
    average_delay = (@broadcast.delay_min + @broadcast.delay_max) / 2.0
    per_hour = [@broadcast.hourly_cap, (3600 / average_delay).floor].min.clamp(1, nil)
    per_day = [@broadcast.daily_cap, per_hour * (window.end_hour - window.start_hour)].min
    { per_hour: per_hour, per_day: per_day, days: count.positive? ? (count.to_f / per_day).ceil : 0,
      window_start: window.start_hour, window_end: window.end_hour, weekdays: window.weekdays }
  end

  def official_estimate(count)
    return { official: true } if @broadcast.inbox.blank?

    limit = Broadcasts::MetaMessagingLimit.new(@broadcast.inbox).daily_limit
    days = limit ? (count.to_f / limit).ceil : 1
    { official: true, meta_limit: limit, unlimited: limit.nil?, per_day: limit, days: count.zero? ? 0 : days }
  end
end
