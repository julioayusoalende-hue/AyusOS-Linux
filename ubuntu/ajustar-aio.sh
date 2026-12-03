#!/bin/bash
set -euo pipefail

raiz=${1:?Indica la raíz de AyusOS}
gestor=$raiz/usr/lib/aio-debian-gui/software_manager/manager.py
# La versión de AiO incluida arranca en Usuario, pero Flathub se instala en Sistema.
if grep -Fq "self.scope.set_active_id('system')" "$gestor"; then
    exit 0
fi
grep -Fq "self.scope.set_active_id('user')" "$gestor"
sed -i "s/self.scope.set_active_id('user')/self.scope.set_active_id('system')/" "$gestor"
