defmodule Pathfinder.LLM.UsageTest do
  use ExUnit.Case, async: true

  alias Pathfinder.LLM.Usage

  test "reads OpenAI usage and fills a missing total" do
    usage =
      Usage.from_openai(%{
        "usage" => %{"prompt_tokens" => 4, "completion_tokens" => 6}
      })

    assert usage == %{prompt_tokens: 4, completion_tokens: 6, total_tokens: 10}
    assert Usage.present?(usage)
  end

  test "reads Ollama eval counts" do
    usage = Usage.from_ollama(%{"prompt_eval_count" => 8, "eval_count" => 3})
    assert usage.total_tokens == 11
  end

  test "missing usage is empty and not present" do
    refute Usage.present?(Usage.from_openai(%{}))
    refute Usage.present?(nil)
    assert Usage.summary(nil) == "token usage was not reported"
  end
end
