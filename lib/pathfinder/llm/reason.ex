defmodule Pathfinder.LLM.Reason do
  @moduledoc """
  Short sentence for why a fallback answered.

  The LiveView shows this next to the provider badge so a failed model
  call is visible without reading logs.
  """

  @spec text(atom(), atom() | nil) :: String.t() | nil
  def text(:fallback, :outage), do: "Fell back because the LLM outage is on."
  def text(:fallback, :timeout), do: "Fell back because the model timed out."
  def text(:fallback, :http), do: "Fell back because the model returned a server error."
  def text(:fallback, :rate_limit), do: "Fell back because the model rate-limited the request."
  def text(:fallback, :invalid), do: "Fell back because the model response was not usable."
  def text(:fallback, :open_circuit), do: "Fell back because the provider circuit is open."
  def text(:fallback, _other), do: "Fell back because no model is configured."
  def text(_provider, _reason), do: nil

  @doc """
  One sentence for a Go deeper failure. Raw error terms stay out of the UI.
  """
  @spec deepen(term()) :: String.t()
  def deepen(:timeout), do: "Couldn't go deeper because the model timed out."
  def deepen(:open_circuit), do: "Couldn't go deeper because the provider circuit is open."
  def deepen(:http), do: "Couldn't go deeper because the model returned a server error."
  def deepen(:rate_limit), do: "Couldn't go deeper because the model rate-limited the request."
  def deepen(:invalid), do: "Couldn't go deeper because the model response was not usable."
  def deepen(:malformed_json), do: "Couldn't go deeper because the model response was not usable."
  def deepen(:outage), do: "Couldn't go deeper because the LLM outage is on."
  def deepen(:unconfigured), do: "Couldn't go deeper because no model is configured."
  def deepen(:save), do: "Couldn't go deeper because the result could not be saved."
  def deepen({:http_status, 429}), do: deepen(:rate_limit)
  def deepen({:http_status, status}) when is_integer(status) and status >= 500, do: deepen(:http)

  def deepen({:http_status, _status}),
    do: "Couldn't go deeper because the model rejected the request."

  def deepen({:exit, _reason}),
    do: "Couldn't go deeper because the request stopped unexpectedly."

  def deepen({:unknown_skills, _ids}),
    do: "Couldn't go deeper because the model response was not usable."

  def deepen(_reason), do: "Couldn't go deeper because the request failed."

  @doc "One sentence for a book expansion failure. Raw terms stay out of the UI."
  @spec book(term()) :: String.t()
  def book(:timeout), do: "Couldn't expand this section because the model timed out."

  def book(:open_circuit),
    do: "Couldn't expand this section because the provider circuit is open."

  def book(:http), do: "Couldn't expand this section because the model returned a server error."

  def book(:rate_limit),
    do: "Couldn't expand this section because the model rate-limited the request."

  def book(:invalid),
    do: "Couldn't expand this section because the model response was not usable."

  def book(:malformed_json), do: book(:invalid)
  def book(:too_short), do: book(:invalid)
  def book(:repeats_parent), do: book(:invalid)
  def book(:empty_body), do: book(:invalid)
  def book(:bad_level), do: book(:invalid)
  def book(:outage), do: "Couldn't expand this section because the LLM outage is on."
  def book(:unconfigured), do: "Couldn't expand this section because no model is configured."
  def book(:save), do: "Couldn't expand this section because the result could not be saved."
  def book({:http_status, 429}), do: book(:rate_limit)
  def book({:http_status, status}) when is_integer(status) and status >= 500, do: book(:http)

  def book({:http_status, _status}),
    do: "Couldn't expand this section because the model rejected the request."

  def book({:exit, _reason}),
    do: "Couldn't expand this section because the request stopped unexpectedly."

  def book(_reason), do: "Couldn't expand this section because the request failed."
end
