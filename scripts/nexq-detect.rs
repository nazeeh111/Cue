// This is the harness only. The pinned detector and language pack stay in .work.
#![allow(dead_code)]
mod question_detector;
mod question_packs;
use question_detector::{QuestionDetector, QuestionLanguage};
use std::io::{self, BufRead};

fn main() {
    let language = QuestionLanguage::from_code("en");
    assert_eq!(language, QuestionLanguage::Pack("en"));
    assert!(question_packs::registry().pack("en").is_some());
    let detector = QuestionDetector::new();
    let mut scores = [0u64; 4];
    for (row, line) in io::stdin().lock().lines().enumerate() {
        let input = line.unwrap();
        let mut fields = input.split('\t');
        let label = fields.next().unwrap();
        let text = fields.next().unwrap();
        let n = fields.next().map(|s|s.parse::<u64>().unwrap()).unwrap_or(1);
        assert!(matches!(label,"Q"|"N") && !text.is_empty() && fields.next().is_none());
        let detected = !detector.detect_questions_in(text, row as u64,"synthetic",language).is_empty();
        let index = match (label == "Q", detected) {
            (true,true) => 0, (false,true) => 1, (true,false) => 2, (false,false) => 3
        };
        if index == 1 || index == 2 { eprintln!("Mismatch at row {}",row+1); }
        scores[index] += n;
    }
    assert!(scores[0]>0 && scores[3]>0);
    println!("TP {} · FP {} · FN {} · TN {}", scores[0],scores[1],scores[2],scores[3]);
}
