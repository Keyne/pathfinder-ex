defmodule Pathfinder.LLM.GrokTest do
  use ExUnit.Case, async: true

  alias Pathfinder.LLM.Grok

  @request %{purpose: :resolve_goal, prompt: "react"}

  test "sends a bearer token and a token cap, then parses JSON content" do
    parent = self()

    http = fn req ->
      send(parent, {:req, req})

      {:ok,
       %{
         status: 200,
         body: %{"choices" => [%{"message" => %{"content" => ~s({"skill_ids":[9]})}}]}
       }}
    end

    assert {:ok, %{"skill_ids" => [9]}, usage} =
             Grok.complete(@request,
               api_key: "test-key",
               http: http,
               max_tokens: 100,
               timeout_ms: 1_000
             )

    assert usage.prompt_tokens == nil

    assert_received {:req, req}
    assert req.body.max_tokens == 100
    assert {"authorization", "Bearer test-key"} in req.headers
  end

  test "strips a json fence" do
    http = fn _req ->
      {:ok,
       %{
         status: 200,
         body: %{
           "choices" => [%{"message" => %{"content" => "```json\n{\"skill_ids\":[9]}\n```"}}]
         }
       }}
    end

    assert {:ok, %{"skill_ids" => [9]}, _usage} =
             Grok.complete(@request, api_key: "test-key", http: http, timeout_ms: 1_000)
  end

  test "reads OpenAI-compatible usage fields" do
    http = fn _req ->
      {:ok,
       %{
         status: 200,
         body: %{
           "choices" => [%{"message" => %{"content" => ~s({"skill_ids":[9]})}}],
           "usage" => %{
             "prompt_tokens" => 11,
             "completion_tokens" => 7,
             "total_tokens" => 18
           }
         }
       }}
    end

    assert {:ok, %{"skill_ids" => [9]},
            %{prompt_tokens: 11, completion_tokens: 7, total_tokens: 18}} =
             Grok.complete(@request, api_key: "test-key", http: http, timeout_ms: 1_000)
  end

  test "reports http 500 and malformed JSON" do
    error = fn _req -> {:ok, %{status: 500, body: %{"error" => "nope"}}} end

    assert {:error, {:http_status, 500}} =
             Grok.complete(@request,
               api_key: "test-key",
               http: error,
               timeout_ms: 1_000,
               retry_delay_ms: 0
             )

    malformed = fn _req ->
      {:ok, %{status: 200, body: %{"choices" => [%{"message" => %{"content" => "not-json"}}]}}}
    end

    assert {:error, :malformed_json} =
             Grok.complete(@request, api_key: "test-key", http: malformed, timeout_ms: 1_000)
  end

  test "times out a slow call" do
    slow = fn _req ->
      Process.sleep(300)
      {:ok, %{status: 200, body: %{}}}
    end

    assert {:error, :timeout} =
             Grok.complete(@request,
               api_key: "test-key",
               http: slow,
               timeout_ms: 40,
               retry_delay_ms: 0
             )
  end

  test "retries once after a 500 and then succeeds" do
    calls = :counters.new(1, [])

    http = fn _req ->
      :counters.add(calls, 1, 1)

      if :counters.get(calls, 1) == 1 do
        {:ok, %{status: 500, body: %{}}}
      else
        {:ok,
         %{
           status: 200,
           body: %{"choices" => [%{"message" => %{"content" => ~s({"skill_ids":[9]})}}]}
         }}
      end
    end

    assert {:ok, %{"skill_ids" => [9]}, _usage} =
             Grok.complete(@request,
               api_key: "test-key",
               http: http,
               timeout_ms: 1_000,
               retry_delay_ms: 0
             )

    assert :counters.get(calls, 1) == 2
  end

  test "does not retry a 400" do
    calls = :counters.new(1, [])

    http = fn _req ->
      :counters.add(calls, 1, 1)
      {:ok, %{status: 400, body: %{"error" => "bad"}}}
    end

    assert {:error, {:http_status, 400}} =
             Grok.complete(@request,
               api_key: "test-key",
               http: http,
               timeout_ms: 1_000,
               retry_delay_ms: 0
             )

    assert :counters.get(calls, 1) == 1
  end

  test "defaults the call timeout to 20 seconds" do
    parent = self()

    http = fn req ->
      send(parent, {:timeout, req.timeout})

      {:ok,
       %{
         status: 200,
         body: %{"choices" => [%{"message" => %{"content" => ~s({"skill_ids":[9]})}}]}
       }}
    end

    assert {:ok, %{"skill_ids" => [9]}, _usage} =
             Grok.complete(@request, api_key: "test-key", http: http)

    assert_received {:timeout, 20_000}
  end

  test "is not configured without an api key" do
    refute Grok.configured?(api_key: nil)
    refute Grok.configured?(api_key: "")
    assert {:error, :not_configured} = Grok.complete(@request, api_key: nil)
  end
end
