// IndexedDB storage for ideas (notation + pitch trace) and their audio.
const Store = (() => {
  const DB_NAME = 'tunescrawl';
  let dbPromise = null;

  function open() {
    if (!dbPromise) {
      dbPromise = new Promise((resolve, reject) => {
        if (!('indexedDB' in window)) return reject(new Error('IndexedDB is not available'));
        const req = indexedDB.open(DB_NAME, 1);
        req.onupgradeneeded = () => {
          const db = req.result;
          db.createObjectStore('ideas', { keyPath: 'id' });
          db.createObjectStore('audio');
        };
        req.onsuccess = () => resolve(req.result);
        req.onerror = () => reject(req.error);
      });
      dbPromise.catch(() => { dbPromise = null; });
    }
    return dbPromise;
  }

  async function run(stores, mode, fn) {
    const db = await open();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(stores, mode);
      let result;
      const req = fn(tx);
      if (req) req.onsuccess = () => { result = req.result; };
      tx.oncomplete = () => resolve(result);
      tx.onerror = () => reject(tx.error);
      tx.onabort = () => reject(tx.error || new Error('Save was interrupted'));
    });
  }

  return {
    open,
    putIdea: (idea) => run('ideas', 'readwrite', (tx) => tx.objectStore('ideas').put(idea)),
    getIdea: (id) => run('ideas', 'readonly', (tx) => tx.objectStore('ideas').get(id)),
    listIdeas: () => run('ideas', 'readonly', (tx) => tx.objectStore('ideas').getAll()),
    putAudio: (id, blob) => run('audio', 'readwrite', (tx) => tx.objectStore('audio').put(blob, id)),
    getAudio: (id) => run('audio', 'readonly', (tx) => tx.objectStore('audio').get(id)),
    deleteIdea: (id) => run(['ideas', 'audio'], 'readwrite', (tx) => {
      tx.objectStore('ideas').delete(id);
      tx.objectStore('audio').delete(id);
    }),
  };
})();
