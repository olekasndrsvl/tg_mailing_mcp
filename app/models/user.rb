class User < ApplicationRecord
  validates :telegram_id, :chat_id, presence: true, uniqueness: true

  scope :telegram_recipients, -> { where("chat_id > 0") }

  def self.search_recipients(query: nil, username: nil, first_name: nil, last_name: nil)
    users = telegram_recipients
    query.to_s.split.each do |word|
      pattern = "%#{sanitize_sql_like(word.delete_prefix("@"))}%"
      users = users.where("username ILIKE :q OR first_name ILIKE :q OR last_name ILIKE :q", q: pattern)
    end

    { username: username&.strip&.delete_prefix("@"), first_name: first_name, last_name: last_name }.each do |field, value|
      next if value.blank?

      users = users.where("#{field} ILIKE ?", "%#{sanitize_sql_like(value.strip)}%")
    end
    users.order(:id)
  end

  def self.register_from_telegram!(message)
    raise ArgumentError, I18n.t("telegram.errors.private_chat") unless message.chat.type == "private"

    sender = message.from
    user = find_or_initialize_by(telegram_id: sender.id)
    user.update!(chat_id: message.chat.id, username: sender.username,
                 first_name: sender.first_name, last_name: sender.last_name)
    user
  end
end
