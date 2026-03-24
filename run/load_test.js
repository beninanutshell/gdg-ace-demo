import http from 'k6/http';
import { check, sleep } from 'k6';

export let options = {
  stages: [
    { duration: '1m', target: 1000  },  // start with 1000 users for a rapide scale up
    { duration: '1m', target: 10 },  // scale down to 10 users
    { duration: '1m', target: 0 },  // scale down to 0 users
  ],
};

export default function () {
  // Replace with your actual Cloud Run service URL
  const res = http.get('https://YOUR_CLOUD_RUN_URL/index.html');
  check(res, { 'status is 200': (r) => r.status === 200 });
  sleep(0.3);
}