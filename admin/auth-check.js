// auth-check.js
import { initializeApp } from 'https://www.gstatic.com/firebasejs/9.23.0/firebase-app.js';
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

// Initialize Firebase
const app = initializeApp(firebaseConfig);
const auth = getAuth(app);

// Admin UIDs that are allowed access
const allowedAdminUids = [
  'INyEXlrNO0eJO0mnq8S7v7zpw0r1'
];

// Function to check if a user is authorized
export function checkAuth() {
  return new Promise((resolve, reject) => {
    onAuthStateChanged(auth, (user) => {
      if (user && allowedAdminUids.includes(user.uid)) {
        resolve(user);
      } else {
        window.location.href = 'log in.html';
        reject(new Error('Unauthorized access'));
      }
    });
  });
}

// Make auth available globally
window.AuthCheck = {
  checkAuth,
  auth,
};