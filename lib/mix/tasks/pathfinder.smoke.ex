defmodule Mix.Tasks.Pathfinder.Smoke do
  @shortdoc "Call Grok for a goal and a suggestion. Needs XAI_API_KEY."

  @moduledoc """
  Calls xAI Grok once to turn a goal into catalog skills, then once for
  advisor suggestions on the resulting path.

  The key is `XAI_API_KEY` in the environment. It is not read from a file.
  When the key is missing, the task prints instructions and exits without
  inventing a completion.

      export XAI_API_KEY=your-key
      mix pathfinder.smoke
  """

  use Mix.Task

  @impl Mix.Task
  def run(_args) do
    Mix.Task.run("app.start")

    case Pathfinder.Smoke.run() do
      {:ok, message} ->
        Mix.shell().info(message)

      {:error, _reason, message} ->
        Mix.shell().error(message)
        exit({:shutdown, 1})
    end
  end
end
