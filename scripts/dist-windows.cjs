'use strict';

const { readFile, writeFile } = require('node:fs/promises');
const { Arch, Platform, build } = require('electron-builder');
const { version } = require('../package.json');

function escapeXml(value) {
  const entities = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&apos;' };
  return value.replace(/[&<>"']/g, character => entities[character]);
}

async function main() {
  if (process.platform !== 'win32') throw new Error('Execute o empacotamento MSIX no Windows.');

  const identityName = process.env.OFFIZ_MSIX_IDENTITY_NAME?.trim();
  const publisher = process.env.OFFIZ_MSIX_PUBLISHER?.trim();
  const publisherDisplayName = process.env.OFFIZ_MSIX_PUBLISHER_DISPLAY_NAME?.trim();
  if (Boolean(identityName) !== Boolean(publisher)) {
    throw new Error('Informe OFFIZ_MSIX_IDENTITY_NAME e OFFIZ_MSIX_PUBLISHER juntos.');
  }

  const [major, minor, patch] = version.split(/[.+-]/).map(Number);
  // A Store exige o primeiro campo positivo e reserva o quarto. A soma
  // preserva a ordem dos pacotes quando o produto passar de 0.x para 1.x.
  const msixVersion = `${major + 1}.${minor}.${patch}.0`;
  if (![major + 1, minor, patch].every(part => Number.isInteger(part) && part >= 0 && part <= 65535)) {
    throw new Error(`A versão ${version} não pode ser usada no manifesto MSIX.`);
  }

  await build({
    targets: Platform.WINDOWS.createTarget(['appx'], Arch.x64),
    publish: 'never',
    config: {
      appx: {
        ...(identityName && { identityName, publisher: escapeXml(publisher) }),
        ...(publisherDisplayName && { publisherDisplayName: escapeXml(publisherDisplayName) }),
      },
      async appxManifestCreated(file) {
        const manifest = await readFile(file, 'utf8');
        const updated = manifest.replace(/(<Identity\b[^>]*\sVersion=")[^"]+("[^>]*>)/,
          (_match, before, after) => `${before}${msixVersion}${after}`);
        if (updated === manifest) throw new Error('A versão do pacote MSIX não pôde ser aplicada ao manifesto.');
        await writeFile(file, updated, 'utf8');
      },
    },
  });
}

main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
