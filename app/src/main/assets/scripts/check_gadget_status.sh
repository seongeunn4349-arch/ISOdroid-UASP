#!/system/bin/sh
# Report whether our mass_storage or UASP gadget is currently bound.

gadget_locate || { echo "false"; exit 0; }

if gadget_is_bound && our_link_present; then
    echo "true"
else
    echo "false"
fi
