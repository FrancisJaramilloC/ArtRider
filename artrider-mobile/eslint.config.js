// Configuración explícita: así `expo lint` no instala nada ni toca package.json por su cuenta.
const { defineConfig } = require('eslint/config');
const expoConfig = require('eslint-config-expo/flat');

module.exports = defineConfig([
  expoConfig,
  { ignores: ['dist/*', '.expo/*', 'scripts/ui-audit/*'] },
]);
