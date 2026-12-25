# frozen_string_literal: true

class PingTool < MCP::Tool
  tool_name "ping"
  description "Check that the MCP server is responding."
  input_schema(properties: {})

  def self.call(**)
    MCP::Tool::Response.new([{ type: "text", text: "pong" }])
  end
end
