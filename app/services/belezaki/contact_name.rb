# O nome da cliente entre belezaki e UniverZAP — regras puras.
#
# Com os dois integrados, o nome que o salão SALVOU no belezaki vale nos dois
# lados: ele troca o nome que o contato trouxe do perfil do WhatsApp. Quando o
# belezaki não tem nome de verdade para a cliente (a ficha só tem o telefone no
# lugar do nome), é o UniverZAP que alimenta o belezaki com o nome que conhece.
#
# "Nome de verdade" é um texto com pelo menos uma letra: "+55 31 98495-6383",
# "5531984956383", "-" ou vazio não contam, nem de um lado nem do outro.
module Belezaki::ContactName
  module_function

  def clean(name)
    name.to_s.gsub(/\s+/, ' ').strip.presence
  end

  def placeholder?(name)
    cleaned = clean(name)
    cleaned.nil? || !cleaned.match?(/\p{L}/)
  end

  # O que fazer com um contato dado o nome que o belezaki tem para o número:
  #   [:rename, nome] — o belezaki tem nome e ele é diferente: o contato passa a usá-lo;
  #   [:offer, nome]  — o belezaki não tem nome e o contato tem: mandar para o belezaki;
  #   [:keep, nil]    — nada a fazer.
  def decide(contact_name:, belezaki_name:)
    unless placeholder?(belezaki_name)
      saved = clean(belezaki_name)
      return saved == clean(contact_name) ? [:keep, nil] : [:rename, saved]
    end
    return [:offer, clean(contact_name)] unless placeholder?(contact_name)

    [:keep, nil]
  end

  # Os jeitos que o mesmo celular brasileiro pode estar gravado no contato: o
  # WhatsApp antigo entrega o número sem o 9º dígito ("553184956383"), o belezaki
  # manda sempre o canônico ("5531984956383").
  def phone_variants(phone)
    digits = phone.to_s.gsub(/\D/, '')
    [digits, other_mobile_form(digits)].compact.map { |variant| "+#{variant}" }
  end

  # 55 + DDD + 9 + 8 dígitos ⇄ 55 + DDD + 8 dígitos de celular (começa em 6–9).
  def other_mobile_form(digits)
    return unless digits.start_with?('55')
    return digits[0, 4] + digits[5..] if digits.length == 13 && digits[4] == '9'

    "#{digits[0, 4]}9#{digits[4..]}" if digits.length == 12 && digits[4].to_i >= 6
  end
end
