-- Force pro-audio profile for Xiaomi Pad 6S Pro (Sheng) audio card.
-- WirePlumber defaults to auto-profile=false, leaving the ALSA device
-- on "off" profile and creating only a Dummy Output sink.
table.insert(alsa_monitor.rules, {
  matches = {
    {
      { "device.name", "matches", "alsa_card.platform-sound" },
    },
  },
  apply_properties = {
    ["api.acp.auto-profile"] = true,
    ["api.acp.auto-port"] = true,
    ["device.profile"] = "pro-audio",
  },
})
