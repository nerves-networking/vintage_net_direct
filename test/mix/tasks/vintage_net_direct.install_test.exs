# SPDX-FileCopyrightText: 2026 Lars Wikman
#
# SPDX-License-Identifier: Apache-2.0
#
defmodule Mix.Tasks.VintageNetDirect.InstallTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  @nerves_new_config """
  import Config

  # Configure the network using vintage_net
  #
  # Update regulatory_domain to your 2-letter country code E.g., "US"
  #
  # See https://github.com/nerves-networking/vintage_net for more information
  config :vintage_net,
    regulatory_domain: "00",
    config: [
      {"usb0", %{type: VintageNetDirect}},
      {"eth0",
       %{
         type: VintageNetEthernet,
         ipv4: %{method: :dhcp}
       }},
      {"wlan0", %{type: VintageNetWiFi}}
    ]
  """

  defp nerves_project(target_exs \\ "import Config\n") do
    test_project(files: %{"config/target.exs" => target_exs})
  end

  defp install(igniter, argv \\ []) do
    Igniter.compose_task(igniter, "vintage_net_direct.install", argv)
  end

  test "adds usb0 to config/target.exs in Nerves projects" do
    igniter =
      nerves_project()
      |> install()
      |> assert_has_patch("config/target.exs", """
      + |config :vintage_net, config: [{"usb0", %{type: VintageNetDirect}}]
      """)
      |> assert_unchanged("config/config.exs")
      |> assert_has_notice(&(&1 =~ ~s("usb0" was added to config/target.exs)))

    assert length(igniter.notices) == 1
    assert igniter.warnings == []
    assert igniter.issues == []
  end

  test "falls back to config/config.exs with a notice" do
    igniter =
      test_project()
      |> install()
      |> assert_creates("config/config.exs", """
      import Config
      config :vintage_net, config: [{"usb0", %{type: VintageNetDirect}}]
      """)
      |> refute_creates("config/target.exs")
      |> assert_has_notice(&(&1 =~ ~s("usb0" was added to config/config.exs)))

    assert length(igniter.notices) == 1
  end

  test "is idempotent" do
    igniter =
      nerves_project()
      |> install()
      |> apply_igniter!()
      |> install()
      |> assert_unchanged()

    assert igniter.notices == []

    test_project()
    |> install(["--direct-ifname", "usb1"])
    |> apply_igniter!()
    |> install(["--direct-ifname", "usb1"])
    |> assert_unchanged()
  end

  test "leaves the Nerves new project config alone" do
    igniter = nerves_project(@nerves_new_config) |> install() |> assert_unchanged()

    assert igniter.notices == []
    assert igniter.warnings == []
  end

  test "keeps a customized usb0" do
    igniter =
      nerves_project("""
      import Config

      config :vintage_net,
        regulatory_domain: "US",
        config: [
          {"usb0", %{type: VintageNetDirect, vintage_net_direct: %{hostname: "my-device"}}},
          {"eth0", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}}
        ]
      """)
      |> install()
      |> assert_unchanged()

    assert igniter.notices == []
  end

  test "keeps usb0 when it's used for something else" do
    config = """
    import Config

    config :vintage_net,
      regulatory_domain: "00",
      config: [
        {"usb0", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}},
        {"wlan0", %{type: VintageNetWiFi, ipv4: %{method: :dhcp}}}
      ]
    """

    igniter = nerves_project(config) |> install() |> assert_unchanged()

    assert igniter.notices == []
  end

  test "appends to the other network interfaces" do
    nerves_project("""
    import Config

    config :vintage_net,
      regulatory_domain: "SE",
      config: [
        {"eth0", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}},
        {"wlan0", %{type: VintageNetWiFi}}
      ]
    """)
    |> install()
    |> apply_igniter!()
    |> assert_content_equals("config/target.exs", """
    import Config

    config :vintage_net,
      regulatory_domain: "SE",
      config: [
        {"eth0", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}},
        {"wlan0", %{type: VintageNetWiFi}},
        {"usb0", %{type: VintageNetDirect}}
      ]
    """)
  end

  test "adds to the base config from vintage_net.install" do
    nerves_project("""
    import Config

    config :vintage_net, regulatory_domain: "US", config: []
    """)
    |> install()
    |> assert_has_patch("config/target.exs", """
    - |config :vintage_net, regulatory_domain: "US", config: []
    + |config :vintage_net, regulatory_domain: "US", config: [{"usb0", %{type: VintageNetDirect}}]
    """)
  end

  test "warns when the network interfaces aren't a list" do
    igniter =
      nerves_project("""
      import Config

      interfaces = [{"eth0", %{type: VintageNetEthernet}}]

      config :vintage_net, regulatory_domain: "US", config: interfaces
      """)
      |> install()
      |> assert_unchanged()
      |> assert_has_warning(&(&1 =~ ~s({"usb0", %{type: VintageNetDirect}})))

    assert igniter.notices == []
  end

  test "--direct-ifname sets the interface name" do
    nerves_project()
    |> install(["--direct-ifname", "usb1"])
    |> assert_has_patch("config/target.exs", """
    + |config :vintage_net, config: [{"usb1", %{type: VintageNetDirect}}]
    """)
    |> assert_has_notice(&(&1 =~ ~s("usb1" was added)))
  end

  test "--direct-ifname adds a second interface next to usb0" do
    igniter =
      nerves_project(@nerves_new_config)
      |> install(["--direct-ifname", "eth1"])
      |> assert_has_patch("config/target.exs", """
      - |    {"wlan0", %{type: VintageNetWiFi}}
      + |    {"wlan0", %{type: VintageNetWiFi}},
      + |    {"eth1", %{type: VintageNetDirect}}
      """)

    assert length(igniter.notices) == 1
  end

  test "invalid --direct-ifname is an issue" do
    for bad <- ["", "has space", "a/b", "sixteen_chars_xx", ~S(e"#{1})] do
      nerves_project()
      |> install(["--direct-ifname", bad])
      |> assert_unchanged()
      |> assert_has_issue(&(&1 =~ "invalid --direct-ifname"))
    end
  end

  test "composes with vintage_net.install in either order" do
    expected = """
    import Config
    config :vintage_net, config: [{"usb0", %{type: VintageNetDirect}}]
    """

    nerves_project()
    |> Igniter.compose_task("vintage_net.install", [])
    |> install()
    |> apply_igniter!()
    |> assert_content_equals("config/target.exs", expected)

    nerves_project()
    |> install()
    |> Igniter.compose_task("vintage_net.install", [])
    |> apply_igniter!()
    |> assert_content_equals("config/target.exs", expected)
  end
end
