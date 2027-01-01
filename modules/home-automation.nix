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
        sopsFile = ../secrets.yaml;
        key = "mqtt/${key}";
        # Mosquitto reads root-owned secrets through systemd credentials.
        restartUnits = [ "mosquitto.service" ];
      };
      zigbeeSecret = key: {
        sopsFile = ../secrets.yaml;
        key = "zigbee/${key}";
        restartUnits = [ "zigbee2mqtt.service" ];
      };
    in
    {
      sops.secrets = {
        "mqtt/homeassistant" = mqttSecret "homeassistant";
        "mqtt/zigbee2mqtt" = mqttSecret "zigbee2mqtt";
        "zigbee/network_key" = zigbeeSecret "network_key";
        "zigbee/pan_id" = zigbeeSecret "pan_id";
        "zigbee/ext_pan_id" = zigbeeSecret "ext_pan_id";
      };

      # Values are hex passwords or JSON numbers/arrays, safe as env-file values.
      # Only placeholders enter the store; sops renders the real values at activation.
      sops.templates."zigbee2mqtt.env" = {
        mode = "0400";
        restartUnits = [ "zigbee2mqtt.service" ];
        content = ''
          ZIGBEE2MQTT_CONFIG_MQTT_PASSWORD=${config.sops.placeholder."mqtt/zigbee2mqtt"}
          ZIGBEE2MQTT_CONFIG_ADVANCED_NETWORK_KEY=${config.sops.placeholder."zigbee/network_key"}
          ZIGBEE2MQTT_CONFIG_ADVANCED_PAN_ID=${config.sops.placeholder."zigbee/pan_id"}
          ZIGBEE2MQTT_CONFIG_ADVANCED_EXT_PAN_ID=${config.sops.placeholder."zigbee/ext_pan_id"}
        '';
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
        extraComponents = [ "default_config" "mqtt" "lutron_caseta" "homekit" ];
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

      services.zigbee2mqtt = {
        enable = true;
        settings = {
          version = 5;
          homeassistant.enabled = true;
          permit_join = false;
          mqtt = {
            server = "mqtt://127.0.0.1:1883";
            user = "zigbee2mqtt";
            base_topic = "zigbee2mqtt";
          };
          serial = {
            port = "tcp://192.168.1.208:6638";
            baudrate = 115200;
            adapter = "zstack";
            disable_led = false;
          };
          frontend = {
            enabled = true;
            host = "0.0.0.0";
            port = 8080;
          };
          advanced = {
            channel = 25;
            transmit_power = 20;
            log_level = "info";
            log_output = [ "console" ];
          };
          # The module preserves these separately from its regenerated main config.
          devices = "devices.yaml";
          groups = "groups.yaml";
        };
      };

      # Zigbee2MQTT frontend (no authentication) and the UI-managed HomeKit bridge.
      networking.firewall.allowedTCPPorts = [ 8080 21064 ];
      # HomeKit discovery via mDNS.
      networking.firewall.allowedUDPPorts = [ 5353 ];

      systemd.services.zigbee2mqtt = {
        wants = [ "mosquitto.service" "network-online.target" ];
        after = [ "mosquitto.service" "network-online.target" ];
        serviceConfig.EnvironmentFile = config.sops.templates."zigbee2mqtt.env".path;
      };
    };
}
