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
    };
}
