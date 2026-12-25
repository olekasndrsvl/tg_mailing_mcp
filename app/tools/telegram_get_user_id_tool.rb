# frozen_string_literal: true

class TelegramGetUserIdTool < MCP::Tool
  tool_name "telegram_get_user_id"
  title "Resolve a Telegram username"
  description "Look up an exact registered username with or without @. Pass the returned user_id to telegram_send_message."
  annotations(read_only_hint: true, destructive_hint: false, open_world_hint: false)
  input_schema(
    properties: { username: { type: "string", minLength: 1, maxLength: 64 } },
    required: ["username"],
    additionalProperties: false
  )

  def self.call(username:)
    handle = username.strip.delete_prefix("@")
    ids = User.telegram_recipients.where("LOWER(username) = LOWER(?)", handle).limit(2).ids unless handle.blank?
    if ids.blank? || ids.size > 1
      key = ids.blank? ? :username_not_found : :ambiguous_username
      text = I18n.t(key, scope: "telegram.errors")
      return MCP::Tool::Response.new([{ type: "text", text: text }], error: true)
    end

    data = { user_id: ids.first }
    MCP::Tool::Response.new([{ type: "text", text: JSON.generate(data) }], structured_content: data)
  end
end
