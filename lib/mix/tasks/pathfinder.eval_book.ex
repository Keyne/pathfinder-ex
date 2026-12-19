defmodule Mix.Tasks.Pathfinder.EvalBook do
  @shortdoc "Score book expansions against learning criteria."

  @moduledoc """
  Scores Level 2 and Level 3 book articles for the cases in
  `priv/eval_book.json` and writes `tmp/pathfinder-eval-book.json`.

  Fallback text is scored when no key is present. When `XAI_API_KEY` is
  set, Grok writes the articles. The key is never printed.

      mix pathfinder.eval_book
      mix pathfinder.eval_book --fallback
  """

  use Mix.Task

  alias Pathfinder.Book.Eval

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("app.start")
    provider = if "--fallback" in args, do: :fallback, else: default_provider()

    case Eval.run(provider: provider) do
      {:ok, report} -> Mix.shell().info(summary(report))
      {:error, reason} -> Mix.raise("Book eval failed: #{inspect(reason)}")
    end
  end

  defp default_provider do
    case System.get_env("XAI_API_KEY") do
      key when is_binary(key) and key != "" -> :grok
      _ -> :fallback
    end
  end

  defp summary(report) do
    """
    Prompt version: #{report.prompt_version}
    Provider: #{report.provider}
    Passed: #{report.passed}
    Failed: #{report.failed}
    Wrote #{Eval.default_out()}
    """
  end
end
