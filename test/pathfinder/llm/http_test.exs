defmodule Pathfinder.LLM.HTTPTest do
  use ExUnit.Case, async: true

  alias Pathfinder.LLM.HTTP

  test "decodes a JSON object wrapped in prose and a fence" do
    text = """
    Here is the plan:
    ```json
    {"skill_ids": [9], "note": "react"}
    ```
    """

    assert {:ok, %{"skill_ids" => [9], "note" => "react"}} = HTTP.decode_content(text)
  end

  test "rejects text with no JSON object" do
    assert {:error, :malformed_json} = HTTP.decode_content("no skills here")
  end
end
