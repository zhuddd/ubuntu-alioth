#!/bin/bash
set -e
cat > /home/k40/.config/monitors.xml <<'EOF'
<monitors version="2">
  <configuration>
    <logicalmonitor>
      <x>0</x>
      <y>0</y>
      <scale>2</scale>
      <primary>yes</primary>
      <transform>
        <rotation>left</rotation>
        <flipped>no</flipped>
      </transform>
      <monitor>
        <monitorspec>
          <connector>DSI-1</connector>
          <vendor>unknown</vendor>
          <product>unknown</product>
          <serial>unknown</serial>
        </monitorspec>
        <mode>
          <width>2400</width>
          <height>1080</height>
          <rate>120</rate>
        </mode>
      </monitor>
    </logicalmonitor>
  </configuration>
</monitors>
EOF
chown k40:k40 /home/k40/.config/monitors.xml
echo WRITTEN
systemctl restart gdm
echo GDM_RESTARTED
