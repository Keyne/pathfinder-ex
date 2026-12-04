defmodule Pathfinder.Levels do
  @moduledoc """
  Levels stored on a profile.

  `0` is none, `1` beginner, `2` working, `3` proficient, and `4` expert.
  A skill at working level or above is met and drops out of the gap.
  """

  @met_level 2

  @spec met?(integer()) :: boolean()
  def met?(level) when is_integer(level), do: level >= @met_level

  @spec met_level() :: 2
  def met_level, do: @met_level

  @spec valid?(term()) :: boolean()
  def valid?(level) when is_integer(level), do: level in 0..4
  def valid?(_level), do: false
end
