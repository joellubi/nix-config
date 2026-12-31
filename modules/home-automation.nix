{ ... }:
{
  flake.modules.nixos.home-automation =
    { config, ... }:
    let
      mqttAcl = [
        "readwrite zigbee2mqtt/#"
        "readwrite homeassistant/#"
      ];
      mqttSecret = key: {
        sopsFile = ../mqtt-secrets.yaml;
        inherit key;
        # Mosquitto reads root-owned secrets through systemd credentials.
        restartUnits = [ "mosquitto.service" ];
      };
    in
    {
      sops.secrets = {
        "mqtt/homeassistant" = mqttSecret "homeassistant";
        "mqtt/zigbee2mqtt" = mqttSecret "zigbee2mqtt";
      };

      services.mosquitto = {
        enable = true;
        persistence = true;
        listeners = [
          {
            address = "127.0.0.1";
            port = 1883;
            settings.allow_anonymous = false;
            users = {
              homeassistant = {
                passwordFile = config.sops.secrets."mqtt/homeassistant".path;
                acl = mqttAcl;
              };
              zigbee2mqtt = {
                passwordFile = config.sops.secrets."mqtt/zigbee2mqtt".path;
                acl = mqttAcl;
              };
            };
          }
        ];
      };

      services.home-assistant = {
        enable = true;
        extraComponents = [ "default_config" "mqtt" ];
        openFirewall = true;
        config = {
          default_config = { };
          homeassistant = {
            unit_system = "us_customary";
            time_zone = "America/New_York";
          };
          http.server_port = 8123;
          recorder.purge_keep_days = 10;
          automation = "!include automations.yaml";
          script = "!include scripts.yaml";
          scene = "!include scenes.yaml";
        };
      };

      # Plain 'f' creates missing files without replacing UI-managed contents.
      systemd.tmpfiles.rules = [
        "f ${config.services.home-assistant.configDir}/automations.yaml 0600 hass hass - []"
        "f ${config.services.home-assistant.configDir}/scripts.yaml 0600 hass hass - {}"
        "f ${config.services.home-assistant.configDir}/scenes.yaml 0600 hass hass - []"
      ];

      systemd.services.home-assistant.after = [ "mosquitto.service" ];
    };
}
