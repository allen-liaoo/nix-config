{
  lib,
  ...
}:

{
  nixpkgs.hostPlatform = "x86_64-linux";

  # Since I swapped MediaTek WIFI card with Intel AX210
  hardware.enableRedistributableFirmware = true;

  # Remap airplane key (F10) from KEY_RFKILL to KEY_PROG1 (XF86Launch1) so the kernel's rfkill-input handler stops toggling all radios on press
  services.udev.extraHwdb = ''
    evdev:input:b0018v32ACp0006*
     KEYBOARD_KEY_100c6=prog1
  '';

  services.automatic-timezoned.enable = true;
  i18n.defaultLocale = "en_US.UTF-8";

  boot.loader = {
    efi.canTouchEfiVariables = true;
    systemd-boot.enable = true;
    systemd-boot.configurationLimit = 10;
  };

  # LUKS devices
  boot.initrd.luks.devices = {
    cryptroot = {
      device = lib.mkForce "/dev/disk/by-partlabel/disk-main-luks"; # conflicts with disko
      allowDiscards = true;
    };
    cryptswap = {
      device = "/dev/disk/by-partlabel/disk-main-swap";
      allowDiscards = true;
    };
  };

  boot.tmp.useTmpfs = true;
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    # memoryPercent defaults to 50
  };

  # suspend then hybernate
  boot.resumeDevice = "/dev/mapper/cryptswap";
  systemd.sleep.settings.Sleep = {
    HibernateDelaySec = "1h";
  };
  # lid close goes through logind, not DMS, so it needs its own suspend-then-hibernate
  services.logind.settings.Login = {
    HandleLidSwitch = "suspend-then-hibernate";
    HandleLidSwitchExternalPower = "suspend";
  };

  # amdgpu (Krackan) intermittently fails to restore gfx/MES after hibernate with async device resume
  # ("resume of IP block <gfx_v11_0> failed -110", "PM: failed to restore async"); resume devices serially
  systemd.tmpfiles.rules = [ "w /sys/power/pm_async - - - - 0" ];
  # pm_async=0 alone didn't fix it: resume still hangs after the luks prompt. With amdgpu in the initrd the boot
  # kernel initializes the gpu (to draw the prompt) and then hands it to the restored image half-initialized;
  # keep it out of the initrd so the image restores the gpu from the state firmware left it in
  hardware.amdgpu.initrd.enable = false;
  # allow all magic SysRq keys so a hung resume can be recovered with Alt+SysRq+S/U/B instead of a hard power-off
  boot.kernel.sysctl."kernel.sysrq" = 1;

  # nixos hardware disabled PSR because there used to be issues on older kernels; reenable now for battery life
  # https://github.com/NixOS/nixos-hardware/blob/33475966110df258f52d05ec4d4cd6394637cbb9/framework/13-inch/common/amd.nix#L14
  hardware.amdgpu.dcDebugMask.disablePsr = false;
}
