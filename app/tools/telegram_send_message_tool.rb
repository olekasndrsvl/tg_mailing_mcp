# frozen_string_literal: true

class TelegramSendMessageTool < MCP::Tool
  tool_name "telegram_send_message"
  title "Send a Telegram message"
  description "Send plain text only when requested. Resolve the recipient with telegram_get_user_id " \
              "or telegram_search_users first. Never guess a user_id or send to an ambiguous recipient."
  input_schema(
    properties: {
      user_id: { type: "integer", minimum: 1, description: "Internal user_id from the recipient lookup" },
      text: { type: "string", minLength: 1, maxLength: 4096 }
    },
    required: ["user_id", "text"],
    additionalProperties: false
  )

  def self.call(user_id:, text:, server_context:)
    bot = server_context[:telegram]
    return failure(:missing_token) unless bot

    user = User.telegram_recipients.find_by(id: user_id)
    return failure(:unregistered) unless user

    message = bot.api.send_message(chat_id: user.chat_id, text: text)
    confirmation = I18n.t("telegram.sent", id: message.message_id)
    MCP::Tool::Response.new([{ type: "text", text: confirmation }])
  rescue Telegram::Bot::Exceptions::ResponseError
    failure(:rejected)
  rescue Faraday::Error
    failure(:unconfirmed)
  end

  def self.failure(key)
    text = I18n.t(key, scope: "telegram.errors")
    MCP::Tool::Response.new([{ type: "text", text: text }], error: true)
  end
end
