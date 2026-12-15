import {describe, expect, it} from 'vitest';

import {storageAllowsUpload} from '../src/lib/kb-file-types';

describe('Files screen: may an upload be tried in this storage state?', () => {
  it('not when the upload route would refuse it every time', () => {
    // `unavailable`: no storage on the account or no Site Key here; the route answers 503.
    expect(storageAllowsUpload('unavailable')).toBe(false);
    expect(storageAllowsUpload('needs_pack')).toBe(false);
    expect(storageAllowsUpload('off')).toBe(false);
  });

  it('yes when storage is on, or when we only could not check (or have not yet)', () => {
    expect(storageAllowsUpload('ok')).toBe(true);
    expect(storageAllowsUpload('unreachable')).toBe(true);
    expect(storageAllowsUpload(undefined)).toBe(true);
  });
});
