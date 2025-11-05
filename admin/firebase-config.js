// firebase-config.js
import { initializeApp } from 'https://www.gstatic.com/firebasejs/9.23.0/firebase-app.js';
import { getDatabase, connectDatabaseEmulator } from 'https://www.gstatic.com/firebasejs/9.23.0/firebase-database.js';
import { getAuth, onAuthStateChanged, connectAuthEmulator } from 'https://www.gstatic.com/firebasejs/9.23.0/firebase-auth.js';
import { getFunctions, connectFunctionsEmulator } from 'https://www.gstatic.com/firebasejs/9.23.0/firebase-functions.js';

const firebaseConfig = {
  apiKey: "AIzaSyBet-y0vGJcfI5QsdOlNCqZKjcAzLbIUuM",
  authDomain: "capstone2-329da.firebaseapp.com", 
  databaseURL: "https://capstone2-329da-default-rtdb.firebaseio.com",
  projectId: "capstone2-329da",
  storageBucket: "capstone2-329da.firebasestorage.app",
  messagingSenderId: "855749664286",
  appId: "1:855749664286:web:31f33ce42c0ffa31be980f"
};

let app;
let db;
let auth;

export const initializeFirebase = () => {
  return new Promise((resolve, reject) => {
    try {
      app = initializeApp(firebaseConfig);
      db = getDatabase(app);
      auth = getAuth(app);
      // Initialize Functions (optional, used if admin calls cloud functions)
      const functions = getFunctions(app);

      // If running locally, connect the SDK to the Firebase emulators
      // This ensures admin pages talk to the local emulated backend instead of production.
      if (location.hostname === 'localhost' || location.hostname === '127.0.0.1') {
        try {
          // default emulator ports (adjust if your emulators show different ports)
          connectAuthEmulator(auth, 'http://localhost:9099');
          connectDatabaseEmulator(db, 'localhost', 9000);
          connectFunctionsEmulator(functions, 'localhost', 5001);
          console.info('Connected Firebase SDK to local emulators (auth, database, functions)');
        } catch (e) {
          console.warn('Could not connect to emulators:', e);
        }
      }
      resolve();
    } catch (error) {
      console.error('Error initializing Firebase:', error);
      reject(error);
    }
  });
};

export const requireAuth = () => {
  return new Promise((resolve, reject) => {
    onAuthStateChanged(auth, (user) => {
      if (user) {
        resolve(user);
      } else {
        window.location.href = 'log in.html';
        reject(new Error('Not authenticated'));
      }
    });
  });
};

export const getDatabase = () => db;
export const getAuth = () => auth;
export const getFunctions = (appInstance = app) => getFunctions(appInstance);

window.FirebaseConfig = {
  initializeFirebase,
  requireAuth, 
  getDatabase,
  getAuth
};