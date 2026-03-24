import http from 'k6/http';
import { check, sleep } from 'k6';

export let options = {
  stages: [
    { duration: '1m',  target: 10  },  // start with 10 users for a rapide scale up
    { duration: '2m',  target: 50  },  // ramp up to 50 users
    { duration: '1m',  target: 100 },  // peak at 100 users
    { duration: '2m',  target: 0   },  // scale down to 0 users
  ],
};

export default function () {
  // Replace with your load balancer's external IP address
  const res = http.get('http://YOUR_LOAD_BALANCER_IP/burn.php?s=0.5');
  check(res, { 'status is 200': (r) => r.status === 200 });
  sleep(0.3);
}