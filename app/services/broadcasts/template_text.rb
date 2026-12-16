# O texto do template como o cliente lê: o corpo aprovado na Meta com as
# variáveis já trocadas. Vai para a timeline do envio e para a prévia do público.
class Broadcasts::TemplateText
  def initialize(inbox, template_params)
    @inbox = inbox
    @params = template_params || {}
  end

  def to_s
    template = @inbox.channel.message_templates.to_a.find { |t| t['name'] == @params['name'] }
    body = template && Array(template['components']).find { |c| c['type'] == 'BODY' }
    return @params['name'].to_s if body.blank? || body['text'].blank?

    fill_in(body['text'])
  end

  private

  def fill_in(text)
    values = @params.dig('processed_params', 'body') || {}
    values.each_with_index.reduce(text) do |acc, ((key, value), index)|
      acc.gsub("{{#{key}}}", value.to_s).gsub("{{#{index + 1}}}", value.to_s)
    end
  end
end
