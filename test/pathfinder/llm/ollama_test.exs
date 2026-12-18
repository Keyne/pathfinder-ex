defmodule Pathfinder.LLM.OllamaTest do
  use ExUnit.Case, async: true

  alias Pathfinder.LLM.Ollama

  @request %{purpose: :explain_steps, prompt: "why", skill_ids: [9]}

  test "caps tokens with num_predict and parses the message content" do
    parent = self()

    http = fn req ->
      send(parent, {:req, req})

      {:ok,
       %{
         status: 200,
         body: %{"message" => %{"content" => ~s({"steps":[{"skill_id":9,"why":"UI"}]})}}
       }}
    end

    assert {:ok, %{"steps" => [%{"skill_id" => 9, "why" => "UI"}]}, usage} =
             Ollama.complete(@request,
               url: "http://127.0.0.1:11434",
               http: http,
               max_tokens: 80,
               timeout_ms: 1_000
             )

    assert usage.prompt_tokens == nil

    assert_received {:req, req}
    assert req.url == "http://127.0.0.1:11434/api/chat"
    assert req.body.options.num_predict == 80
    assert req.body.stream == false
  end

  test "reads prompt_eval_count and eval_count" do
    http = fn _req ->
      {:ok,
       %{
         status: 200,
         body: %{
           "message" => %{"content" => ~s({"steps":[{"skill_id":9,"why":"UI"}]})},
           "prompt_eval_count" => 20,
           "eval_count" => 9
         }
       }}
    end

    assert {:ok, _payload, %{prompt_tokens: 20, completion_tokens: 9, total_tokens: 29}} =
             Ollama.complete(@request,
               url: "http://ollama.local",
               http: http,
               timeout_ms: 1_000
             )
  end

  test "reports http 500, malformed JSON, and timeout" do
    assert {:error, {:http_status, 500}} =
             Ollama.complete(@request,
               url: "http://ollama.local",
               timeout_ms: 1_000,
               retry_delay_ms: 0,
               http: fn _req -> {:ok, %{status: 500, body: %{}}} end
             )

    assert {:error, :malformed_json} =
             Ollama.complete(@request,
               url: "http://ollama.local",
               timeout_ms: 1_000,
               http: fn _req ->
                 {:ok, %{status: 200, body: %{"message" => %{"content" => "nope"}}}}
               end
             )

    assert {:error, :timeout} =
             Ollama.complete(@request,
               url: "http://ollama.local",
               timeout_ms: 40,
               retry_delay_ms: 0,
               http: fn _req ->
                 Process.sleep(300)
                 {:ok, %{status: 200, body: %{}}}
               end
             )
  end

  test "is not configured without a base url" do
    refute Ollama.configured?(url: nil)
    assert {:error, :not_configured} = Ollama.complete(@request, url: nil)
  end
end
