// firebase-config.js
import { initializeApp } from 'https://www.gstatic.com/firebasejs/9.23.0/firebase-app.js';
import { getDatabase } from 'https://www.gstatic.com/firebasejs/9.23.0/firebase-database.js';
import { getAuth, onAuthStateChanged } from 'https://www.gstatic.com/firebasejs/9.23.0/firebase-auth.js';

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

window.FirebaseConfig = {
  initializeFirebase,
  requireAuth, 
  getDatabase,
  getAuth
};