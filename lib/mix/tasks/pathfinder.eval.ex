defmodule Mix.Tasks.Pathfinder.Eval do
  @shortdoc "Score Grok on the fixed goal set. Needs XAI_API_KEY."

  @moduledoc """
  Calls xAI Grok once per goal in `priv/eval_goals.json`, checks catalog
  and prerequisite contracts, and writes `tmp/pathfinder-eval.json`.

  The key is `XAI_API_KEY` in the environment. When the key is missing,
  the task prints instructions and exits without inventing a completion.

      export XAI_API_KEY=your-key
      mix pathfinder.eval
  """

  use Mix.Task

  @impl Mix.Task
  def run(_args) do
    Mix.Task.run("app.start")

    case Pathfinder.Eval.run() do
      {:ok, report} ->
        Mix.shell().info(summary(report))

      {:error, _reason, message} ->
        Mix.shell().error(message)
        exit({:shutdown, 1})
    end
  end

  defp summary(report) do
    """
    Prompt version: #{report.prompt_version}
    Passed: #{report.passed}
    Failed: #{report.failed}
    Wrote #{Pathfinder.Eval.default_out()}
    """
  end
end
