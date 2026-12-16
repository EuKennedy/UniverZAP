# Resolves `{contact.*}` tokens inside a broadcast's template config so each
# recipient gets their own copy. Deep-dupes first: without it one recipient's
# resolved name would leak into the next.
#
# Supported: {contact.name}, {contact.whatsapp_name} (or
# {contact.whatsapp_name.FALLBACK}), {contact.phone_number}, {contact.email}
# and {contact.attr.KEY} for custom attributes.
class Broadcasts::ContactTokenResolver
  TOKEN = /\{contact\.([a-z_]+)(?:\.([^}]+))?\}/

  def initialize(contact)
    @contact = contact
  end

  def resolve(raw)
    return raw if raw.blank?

    walk(Marshal.load(Marshal.dump(raw)))
  end

  private

  def walk(node)
    case node
    when Hash then node.transform_values { |v| walk(v) }
    when Array then node.map { |v| walk(v) }
    when String then node.gsub(TOKEN) { value_for(Regexp.last_match(1), Regexp.last_match(2)) }
    else node
    end
  end

  def value_for(field, key)
    case field
    when 'name' then @contact.name.to_s
    when 'whatsapp_name' then whatsapp_name(key)
    when 'phone', 'phone_number' then @contact.phone_number.to_s
    when 'email' then @contact.email.to_s
    when 'attr', 'custom' then (@contact.custom_attributes || {})[key].to_s
    else ''
    end
  end

  # Como a pessoa se chama no próprio WhatsApp (o nome do perfil), não o nome
  # salvo na agenda, que costuma vir com apelido interno ("Renata Aln Liso 9").
  # Sem perfil conhecido, vale a palavra depois do ponto
  # ({contact.whatsapp_name.Profissional}) ou, sem ela, o primeiro nome salvo.
  def whatsapp_name(fallback)
    profile = readable((@contact.additional_attributes || {})['whatsapp_name'])
    return profile if profile.match?(/\p{L}/)
    return fallback if fallback.present?

    readable(@contact.name).split.first.to_s.capitalize
  end

  # Sem emoji, "~" e números: "Oi 🌸Lu🌸" ou "Oi 5531…" denuncia a automação.
  def readable(name)
    name.to_s.gsub(/[^\p{L}\p{M}\s'.-]/, '').squish
  end
end
