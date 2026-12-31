# moonbaby Vite example

A minimal Vite project that imports `mount` from the built `moonbaby` npm
package (`workspace` builds the package with `tools/build_npm_package.sh` into
`_build/npm/moonbaby` and installs the local tarball via
`tools/check_npm_package.sh`).

```bash
tools/build_npm_package.sh
cd demo/08-embed/vite-example
npm install
npm run dev      # or: npm run build && npm run preview
```

The page reports `MOONBABY_VITE_OK` in `#vite-status` once the first frame has
been captured. This example is written in S9 and exercised in the release
round (`tools/check_npm_package.sh`).
