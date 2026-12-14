"""Regression cases for level coupling; these previously produced Legnicka bumps."""
import unittest
from road_levels import solve

def record(points,foot=False,lift=0):return dict(points=points,foot=foot,lift=lift)
class Levels(unittest.TestCase):
    def test_footbridge_does_not_raise_street(self):
        street=record([(-100,0),(0,0),(100,0)])
        bridge=record([(-10,30),(10,30)],True,6)
        ramp=record([(10,30),(20,20),(0,0)],True)
        solve([street,bridge,ramp])
        self.assertEqual(street['heights'],[0,0,0])
        self.assertEqual(bridge['heights'],[6,6])
        self.assertEqual(ramp['heights'][-1],0)
        self.assertGreater(ramp['heights'][1],0)
        self.assertLess(ramp['heights'][1],6)
    def test_real_motor_bridge_retains_gradual_approach(self):
        bridge=record([(0,0),(20,0)],lift=6)
        approach=record([(-200,0),(-100,0),(0,0)])
        crossing=record([(-100,-100),(-100,0)],True)
        solve([bridge,approach,crossing])
        self.assertEqual(bridge['heights'],[6,6])
        self.assertAlmostEqual(approach['heights'][1],1.5)
        self.assertEqual(approach['heights'][0],0)
        self.assertEqual(crossing['heights'][-1],approach['heights'][1])
if __name__=='__main__':unittest.main()
