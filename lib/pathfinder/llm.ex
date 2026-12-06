defmodule Pathfinder.LLM do
  @moduledoc """
  Behaviour for one completion provider.

  `complete/2` returns decoded JSON and does not check skill ids.
  `Pathfinder.LLM.Router` validates the payload and falls through when
  the provider is unusable.
  """

  @type purpose :: :resolve_goal | :explain_steps | :suggest | :deepen

  @type request :: %{
          required(:purpose) => purpose(),
          required(:prompt) => String.t(),
          optional(:goal) => String.t(),
          optional(:skill_ids) => [pos_integer()]
        }

  @callback configured?(keyword()) :: boolean()
  @callback complete(request(), keyword()) :: {:ok, map()} | {:error, term()}
end
