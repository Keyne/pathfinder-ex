defmodule Pathfinder.LLM.Usage do
  @moduledoc """
  Token counts from one provider response.

  Grok uses the OpenAI-compatible `usage` object. Ollama uses
  `prompt_eval_count` and `eval_count`. Missing fields stay nil.
  The deterministic fallback has no usage.
  """

  require Logger

  @type t :: %{
          prompt_tokens: non_neg_integer() | nil,
          completion_tokens: non_neg_integer() | nil,
          total_tokens: non_neg_integer() | nil
        }

  @empty %{prompt_tokens: nil, completion_tokens: nil, total_tokens: nil}

  @spec empty() :: t()
  def empty, do: @empty

  @spec from_openai(term()) :: t()
  def from_openai(%{"usage" => usage}) when is_map(usage) do
    prompt = int(usage["prompt_tokens"])
    completion = int(usage["completion_tokens"])
    total = int(usage["total_tokens"]) || sum(prompt, completion)
    %{prompt_tokens: prompt, completion_tokens: completion, total_tokens: total}
  end

  def from_openai(_body), do: empty()

  @spec from_ollama(term()) :: t()
  def from_ollama(body) when is_map(body) do
    prompt = int(body["prompt_eval_count"])
    completion = int(body["eval_count"])
    %{prompt_tokens: prompt, completion_tokens: completion, total_tokens: sum(prompt, completion)}
  end

  def from_ollama(_body), do: empty()

  @spec present?(t() | nil) :: boolean()
  def present?(%{total_tokens: n}) when is_integer(n), do: true
  def present?(%{prompt_tokens: n}) when is_integer(n), do: true
  def present?(%{completion_tokens: n}) when is_integer(n), do: true
  def present?(_usage), do: false

  @spec log(atom(), atom() | nil, t() | nil) :: :ok
  def log(provider, operation, usage) do
    usage = usage || empty()

    Logger.info("llm token usage",
      provider: provider,
      operation: operation,
      prompt_tokens: usage.prompt_tokens,
      completion_tokens: usage.completion_tokens,
      total_tokens: usage.total_tokens
    )
  end

  @spec add(t(), t()) :: t()
  def add(left, right) do
    %{
      prompt_tokens: add_num(left.prompt_tokens, right.prompt_tokens),
      completion_tokens: add_num(left.completion_tokens, right.completion_tokens),
      total_tokens: add_num(left.total_tokens, right.total_tokens)
    }
  end

  @spec summary(t() | nil) :: String.t()
  def summary(usage) do
    if present?(usage) do
      "#{show(usage.prompt_tokens)} prompt + #{show(usage.completion_tokens)} completion = #{show(usage.total_tokens)} tokens"
    else
      "token usage was not reported"
    end
  end

  defp int(n) when is_integer(n) and n >= 0, do: n
  defp int(_n), do: nil

  defp sum(a, b) when is_integer(a) and is_integer(b), do: a + b
  defp sum(_a, _b), do: nil

  defp add_num(nil, nil), do: nil
  defp add_num(nil, n) when is_integer(n), do: n
  defp add_num(n, nil) when is_integer(n), do: n
  defp add_num(a, b) when is_integer(a) and is_integer(b), do: a + b

  defp show(n) when is_integer(n), do: Integer.to_string(n)
  defp show(_n), do: "?"
end
