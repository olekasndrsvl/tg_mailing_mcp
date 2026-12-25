# frozen_string_literal: true

class TelegramSearchUsersTool < MCP::Tool
  tool_name "telegram_search_users"
  title "Find Telegram recipients"
  description "List registered users or search by partial username, first or last name. " \
              "Filters are combined. If several people match, ask the user to choose before sending."
  annotations(read_only_hint: true, destructive_hint: false, open_world_hint: false)
  input_schema(
    properties: {
      query: { type: "string", maxLength: 128, description: "Words to match across all three fields" },
      username: { type: "string", maxLength: 64 },
      first_name: { type: "string", maxLength: 128 },
      last_name: { type: "string", maxLength: 128 },
      page: { type: "integer", minimum: 1, maximum: 2_147_483_647, default: 1 },
      per_page: { type: "integer", minimum: 1, maximum: 100, default: 20 }
    },
    additionalProperties: false
  )

  def self.call(page: 1, per_page: 20, query: nil, username: nil, first_name: nil, last_name: nil)
    users = User.search_recipients(query:, username:, first_name:, last_name:)
    total = users.count
    rows = users.offset((page - 1) * per_page).limit(per_page).pluck(:id, :username, :first_name, :last_name)
    data = {
      users: rows.map { |user_id, username, first_name, last_name| { user_id:, username:, first_name:, last_name: } },
      page:, per_page:, total:, total_pages: (total + per_page - 1) / per_page
    }
    MCP::Tool::Response.new([{ type: "text", text: JSON.generate(data) }], structured_content: data)
  end
end
